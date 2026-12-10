from pydantic import BaseModel, Field
from typing import Literal, Optional
from uuid import UUID
from datetime import datetime


class GenerationTask(str):
    SKETCH_TO_RENDER = "sketch_to_render"
    PRINT_GENERATION = "print_generation"
    RECOLOR = "recolor"
    MODEL_PREVIEW = "model_preview"


class GenerationRequest(BaseModel):
    task: Literal[
        "sketch_to_render",
        "print_generation",
        "recolor",
        "model_preview",
    ]
    prompt: str = Field(min_length=1, max_length=4000)
    image_url: Optional[str] = None
    model: str = "default"
    webhook_url: Optional[str] = None
    parameters: dict = Field(default_factory=dict)


class GenerationResponse(BaseModel):
    job_id: UUID
    status: str
    created_at: datetime


class JobStatus(str):
    QUEUED = "queued"
    PROCESSING = "processing"
    COMPLETED = "completed"
    FAILED = "failed"
    CANCELLED = "cancelled"


class JobResponse(BaseModel):
    job_id: UUID
    status: JobStatus
    task: str
    prompt: str
    result_urls: list[str] = Field(default_factory=list)
    error: Optional[str] = None
    created_at: datetime
    updated_at: datetime
    completed_at: Optional[datetime] = None


class WebhookPayload(BaseModel):
    job_id: UUID
    status: JobStatus
    result_urls: list[str] = Field(default_factory=list)
    error: Optional[str] = None