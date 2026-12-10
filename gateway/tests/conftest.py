import pytest
import os
import sys
from pathlib import Path

# Add gateway to path
gateway_path = Path(__file__).parent.parent
sys.path.insert(0, str(gateway_path))

# Set test environment variables
os.environ.setdefault("FAL_API_KEY", "test_fal_key")
os.environ.setdefault("OPENAI_API_KEY", "test_openai_key")
os.environ.setdefault("SUPABASE_URL", "https://test.supabase.co")
os.environ.setdefault("SUPABASE_ANON_KEY", "test_anon_key")
os.environ.setdefault("SUPABASE_SERVICE_ROLE_KEY", "test_service_key")
os.environ.setdefault("JWT_SECRET_KEY", "test_secret_key")


@pytest.fixture
def mock_supabase():
    """Mock Supabase client for testing."""
    from unittest.mock import MagicMock
    mock = MagicMock()
    return mock


@pytest.fixture
def sample_generation_request():
    """Sample generation request for testing."""
    from app.schemas.generation import GenerationRequest
    return GenerationRequest(
        task="sketch_to_render",
        prompt="A beautiful evening gown, silk, red",
        model="fal"
    )


@pytest.fixture
def sample_job_response():
    """Sample job response for testing."""
    from app.schemas.generation import JobResponse, JobStatus
    from uuid import uuid4
    from datetime import datetime, timezone
    return JobResponse(
        job_id=uuid4(),
        status=JobStatus.QUEUED,
        task="sketch_to_render",
        prompt="A beautiful evening gown",
        created_at=datetime.now(timezone.utc),
        updated_at=datetime.now(timezone.utc),
    )