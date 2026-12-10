from fastapi import APIRouter, HTTPException, Query, Depends
from uuid import UUID
from typing import Optional
from datetime import datetime, timezone

from app.schemas.generation import JobResponse, JobStatus
from app.config import settings
from supabase import create_client

router = APIRouter()


async def get_user_id(authorization: Optional[str] = None) -> Optional[str]:
    """Extract user ID from Supabase JWT token."""
    if not authorization or not authorization.startswith("Bearer "):
        return None
    # In production, verify JWT and extract user_id
    # For now, return a placeholder - actual implementation would decode JWT
    return None


@router.get("/{job_id}", response_model=JobResponse)
async def get_job(job_id: UUID, user_id: Optional[str] = Depends(get_user_id)):
    supabase = create_client(settings.supabase_url, settings.supabase_service_role_key)
    query = supabase.table("generation_jobs").select("*").eq("job_id", str(job_id))
    if user_id:
        query = query.eq("user_id", user_id)
    response = query.execute()

    if not response.data:
        raise HTTPException(status_code=404, detail="Job not found")

    return JobResponse(**response.data[0])


@router.get("/", response_model=list[JobResponse])
async def list_jobs(
    status: Optional[JobStatus] = None,
    limit: int = Query(50, le=100),
    offset: int = Query(0, ge=0),
    user_id: Optional[str] = Depends(get_user_id),
):
    supabase = create_client(settings.supabase_url, settings.supabase_service_role_key)
    query = supabase.table("generation_jobs").select("*").order("created_at", desc=True).range(offset, offset + limit - 1)

    if user_id:
        query = query.eq("user_id", user_id)

    if status:
        query = query.eq("status", status.value)

    response = query.execute()
    return [JobResponse(**job) for job in response.data]


@router.delete("/{job_id}")
async def delete_job(job_id: UUID, user_id: Optional[str] = Depends(get_user_id)):
    supabase = create_client(settings.supabase_url, settings.supabase_service_role_key)
    query = supabase.table("generation_jobs").delete().eq("job_id", str(job_id))
    if user_id:
        query = query.eq("user_id", user_id)
    response = query.execute()

    if not response.data:
        raise HTTPException(status_code=404, detail="Job not found")

    return {"job_id": str(job_id), "deleted": True}