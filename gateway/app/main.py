from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from app.config import settings
from app.routes import generation, jobs, health


app = FastAPI(
    title="AtelierAI Gateway",
    version="0.1.0",
    description="AI gateway for AtelierAI fashion design studio",
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.allowed_origins,
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

app.include_router(health.router, tags=["Health"])
app.include_router(generation.router, prefix="/api/v1/generation", tags=["Generation"])
app.include_router(jobs.router, prefix="/api/v1/jobs", tags=["Jobs"])


@app.get("/")
async def root():
    return {
        "name": "AtelierAI Gateway",
        "version": "0.1.0",
        "status": "running",
    }