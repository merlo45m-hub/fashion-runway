from fastapi import APIRouter, HTTPException, Depends, BackgroundTasks, Header
from uuid import uuid4, UUID
from datetime import datetime, timezone
from typing import Optional

from app.schemas.generation import (
    GenerationRequest,
    GenerationResponse,
    JobStatus,
    JobResponse,
)
from app.services.model_router import ModelRouter
from app.services.credit_manager import CreditManager, get_credit_manager

router = APIRouter()


async def get_user_id(authorization: Optional[str] = Header(None)) -> Optional[str]:
    """Extract user ID from Supabase JWT token."""
    if not authorization or not authorization.startswith("Bearer "):
        return None
    # In production, verify JWT and extract user_id
    # For now, return a placeholder - actual implementation would decode JWT
    return None


@router.post("/", response_model=GenerationResponse)
async def generate(
    request: GenerationRequest,
    background_tasks: BackgroundTasks,
    credit_manager: CreditManager = Depends(get_credit_manager),
    user_id: Optional[str] = Depends(get_user_id),
):
    job_id = uuid4()

    credits_required = _estimate_credits(request.task)

    has_credits = await credit_manager.check_and_reserve(job_id, credits_required, user_id)
    if not has_credits:
        raise HTTPException(
            status_code=402,
            detail="Insufficient credits for generation",
        )

    model_router = ModelRouter()
    provider = model_router.resolve_provider(request.task, request.model)

    job = JobResponse(
        job_id=job_id,
        status=JobStatus.QUEUED,
        task=request.task,
        prompt=request.prompt,
        created_at=datetime.now(timezone.utc),
        updated_at=datetime.now(timezone.utc),
    )

    await _save_job(job, user_id)

    background_tasks.add_task(
        _process_generation_job,
        job_id=job_id,
        request=request,
        provider=provider,
        user_id=user_id,
    )

    return GenerationResponse(
        job_id=job_id,
        status=JobStatus.QUEUED,
        created_at=job.created_at,
    )


@router.post("/{job_id}/cancel")
async def cancel_generation(job_id: UUID):
    await _update_job_status(job_id, JobStatus.CANCELLED)
    return {"job_id": str(job_id), "status": JobStatus.CANCELLED}


async def _process_generation_job(
    job_id: UUID,
    request: GenerationRequest,
    provider: str,
    user_id: Optional[str] = None,
):
    await _update_job_status(job_id, JobStatus.PROCESSING)

    try:
        result_urls = await _call_provider(
            provider=provider,
            task=request.task,
            prompt=request.prompt,
            image_url=request.image_url,
            parameters=request.parameters,
        )

        await _complete_job(job_id, result_urls)

        if request.webhook_url:
            await _send_webhook(request.webhook_url, job_id, JobStatus.COMPLETED, result_urls)

    except Exception as e:
        await _fail_job(job_id, str(e))

        if request.webhook_url:
            await _send_webhook(request.webhook_url, job_id, JobStatus.FAILED, [], str(e))


def _estimate_credits(task: str) -> int:
    estimates = {
        "sketch_to_render": 10,
        "print_generation": 5,
        "recolor": 3,
        "model_preview": 15,
    }
    return estimates.get(task, 10)


async def _call_provider(
    provider: str,
    task: str,
    prompt: str,
    image_url: Optional[str],
    parameters: dict,
) -> list[str]:
    if provider == "fal":
        from app.services.fal_provider import FalProvider
        fal = FalProvider()
        return await fal.generate(task, prompt, image_url, parameters)
    elif provider == "openai":
        from app.services.openai_provider import OpenAIProvider
        openai = OpenAIProvider()
        return await openai.generate(task, prompt, image_url, parameters)
    else:
        raise ValueError(f"Unknown provider: {provider}")


async def _save_job(job: JobResponse, user_id: Optional[str] = None) -> None:
    from app.config import settings
    from supabase import create_client

    supabase = create_client(settings.supabase_url, settings.supabase_service_role_key)
    data = job.model_dump(mode="json")
    if user_id:
        data["user_id"] = user_id
    supabase.table("generation_jobs").insert(data).execute()


async def _update_job_status(job_id: UUID, status: JobStatus) -> None:
    from app.config import settings
    from supabase import create_client
    from datetime import datetime, timezone

    supabase = create_client(settings.supabase_url, settings.supabase_service_role_key)
    supabase.table("generation_jobs").update({
        "status": status.value,
        "updated_at": datetime.now(timezone.utc).isoformat(),
    }).eq("job_id", str(job_id)).execute()


async def _complete_job(job_id: UUID, result_urls: list[str]) -> None:
    from app.config import settings
    from supabase import create_client
    from datetime import datetime, timezone

    supabase = create_client(settings.supabase_url, settings.supabase_service_role_key)
    supabase.table("generation_jobs").update({
        "status": JobStatus.COMPLETED.value,
        "result_urls": result_urls,
        "updated_at": datetime.now(timezone.utc).isoformat(),
        "completed_at": datetime.now(timezone.utc).isoformat(),
    }).eq("job_id", str(job_id)).execute()


async def _fail_job(job_id: UUID, error: str) -> None:
    from app.config import settings
    from supabase import create_client
    from datetime import datetime, timezone

    supabase = create_client(settings.supabase_url, settings.supabase_service_role_key)
    supabase.table("generation_jobs").update({
        "status": JobStatus.FAILED.value,
        "error": error,
        "updated_at": datetime.now(timezone.utc).isoformat(),
    }).eq("job_id", str(job_id)).execute()


async def _send_webhook(
    webhook_url: str,
    job_id: UUID,
    status: JobStatus,
    result_urls: list[str],
    error: Optional[str] = None,
) -> None:
    import httpx

    payload = {
        "job_id": str(job_id),
        "status": status.value,
        "result_urls": result_urls,
        "error": error,
    }

    async with httpx.AsyncClient() as client:
        try:
            await client.post(webhook_url, json=payload, timeout=10.0)
        except Exception:
            pass