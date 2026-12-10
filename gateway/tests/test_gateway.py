import pytest
from fastapi.testclient import TestClient
from app.main import app


client = TestClient(app)


def test_root():
    response = client.get("/")
    assert response.status_code == 200
    assert response.json()["name"] == "AtelierAI Gateway"


def test_health():
    response = client.get("/health")
    assert response.status_code == 200
    assert response.json()["status"] == "healthy"


def test_ready():
    response = client.get("/ready")
    assert response.status_code == 200
    assert response.json()["status"] == "ready"


def test_generation_schema():
    from app.schemas.generation import GenerationRequest, GenerationResponse

    request = GenerationRequest(
        task="sketch_to_render",
        prompt="A beautiful evening gown",
        model="default"
    )
    assert request.task == "sketch_to_render"
    assert request.prompt == "A beautiful evening gown"