from fastapi import APIRouter

router = APIRouter()


@router.get("/health")
async def health():
    return {"status": "healthy", "service": "atelierai-gateway"}


@router.get("/ready")
async def ready():
    return {"status": "ready", "service": "atelierai-gateway"}