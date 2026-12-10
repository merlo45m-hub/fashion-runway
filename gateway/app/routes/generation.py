from fastapi import APIRouter, HTTPException, Depends, BackgroundTasks
from uuid import uuid4
from datetime import datetime, timezone

from app.schemas.generation import (
    GenerationRequest,
    GenerationResponse,
    JobStatus,
    JobResponse,
)
from app.services.model_router import ModelRouter
from app.services.credit_manager import CreditManager, get_credit_manager

router = APIRouter()


@router.post("/", response_model=GenerationResponse)
async def generate(
    request: GenerationRequest,
    background_tasks: BackgroundTasks,
    credit_manager: CreditManager = Depends(get_credit_manager),
):
    job_id = uuid4()

    credits_required = _estimate_credits(request.task)

    has_credits = await credit_manager.check_and_reserve(job_id, credits_required)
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

    await _save_job(job)

    background_tasks.add_task(
        _process_generation_job,
        job_id=job_id,
        request=request,
        provider=provider,
    )

    return GenerationResponse(
        job_id=job_id,
        status=JobStatus.QUEUED,
        created_at=job.created_at,
    )


@router.post("/{job_id}/cancel")
async def cancel_generation(job_id: str):
    await _update_job_status(job_id, JobStatus.CANCELLED)
    return {"job_id": job_id, "status": JobStatus.CANCELLED}


async def _process_generation_job(
    job_id: uuid4,
    request: GenerationRequest,
    provider: str,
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
    image_url: str | None,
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


async def _save_job(job: JobResponse) -> None:
    from app.config import settings
    from supabase import create_client

    supabase = create_client(settings.supabase_url, settings.supabase_service_role_key)
    supabase.table("generation_jobs").insert(job.model_dump(mode="json")).execute()


async def _update_job_status(job_id: uuid4, status: JobStatus) -> None:
    from app.config import settings
    from supabase import create_client
    from datetime import datetime, timezone

    supabase = create_client(settings.supabase_url, settings.supabase_service_role_key)
    supabase.table("generation_jobs").update({
        "status": status.value,
        "updated_at": datetime.now(timezone.utc).isoformat(),
    }).eq("job_id", str(job_id)).execute()


async def _complete_job(job_id: uuid4, result_urls: list[str]) -> None:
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


async def _fail_job(job_id: uuid4, error: str) -> None:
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
    job_id: uuid4,
    status: JobStatus,
    result_urls: list[str],
    error: str | None = None,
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