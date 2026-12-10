import pytest
from unittest.mock import AsyncMock, patch, MagicMock
import httpx

from app.services.fal_provider import FalProvider
from app.services.openai_provider import OpenAIProvider
from app.services.model_router import ModelRouter
from app.services.credit_manager import CreditManager
from app.schemas.generation import GenerationRequest, GenerationTask


class TestModelRouter:
    def test_resolve_provider_fal(self):
        router = ModelRouter()
        provider = router.resolve_provider("sketch_to_render", "fal")
        assert provider == "fal"

    def test_resolve_provider_openai(self):
        router = ModelRouter()
        provider = router.resolve_provider("print_generation", "openai")
        assert provider == "openai"

    def test_resolve_provider_default(self):
        router = ModelRouter()
        provider = router.resolve_provider("sketch_to_render", "default")
        assert provider == "fal"

    def test_get_available_models(self):
        router = ModelRouter()
        models = router.get_available_models("sketch_to_render")
        assert "fal" in models
        assert "openai" in models


class TestFalProvider:
    @pytest.fixture
    def provider(self):
        with patch.dict("os.environ", {"FAL_API_KEY": "test_key"}):
            return FalProvider()

    @pytest.mark.asyncio
    async def test_generate_success(self, provider):
        mock_response = MagicMock()
        mock_response.status_code = 200
        mock_response.json.return_value = {
            "images": [{"url": "https://example.com/image1.png"}]
        }

        with patch("httpx.AsyncClient.post", new_callable=AsyncMock) as mock_post:
            mock_post.return_value = mock_response

            urls = await provider.generate(
                task="sketch_to_render",
                prompt="test prompt",
                image_url=None,
                parameters={}
            )

            assert urls == ["https://example.com/image1.png"]
            mock_post.assert_called_once()

    @pytest.mark.asyncio
    async def test_generate_rate_limit_retry(self, provider):
        mock_response_429 = MagicMock()
        mock_response_429.status_code = 429

        mock_response_200 = MagicMock()
        mock_response_200.status_code = 200
        mock_response_200.json.return_value = {
            "images": [{"url": "https://example.com/image1.png"}]
        }

        with patch("httpx.AsyncClient.post", new_callable=AsyncMock) as mock_post:
            mock_post.side_effect = [mock_response_429, mock_response_200]

            with patch("asyncio.sleep", new_callable=AsyncMock) as mock_sleep:
                urls = await provider.generate(
                    task="sketch_to_render",
                    prompt="test prompt",
                    image_url=None,
                    parameters={}
                )

                assert urls == ["https://example.com/image1.png"]
                assert mock_post.call_count == 2
                mock_sleep.assert_called_once()

    @pytest.mark.asyncio
    async def test_generate_error(self, provider):
        mock_response = MagicMock()
        mock_response.status_code = 500
        mock_response.text = "Internal Server Error"

        with patch("httpx.AsyncClient.post", new_callable=AsyncMock) as mock_post:
            mock_post.return_value = mock_response

            with pytest.raises(Exception, match="fal.ai error"):
                await provider.generate(
                    task="sketch_to_render",
                    prompt="test prompt",
                    image_url=None,
                    parameters={}
                )


class TestOpenAIProvider:
    @pytest.fixture
    def provider(self):
        with patch.dict("os.environ", {"OPENAI_API_KEY": "test_key"}):
            return OpenAIProvider()

    @pytest.mark.asyncio
    async def test_generate_success(self, provider):
        mock_response = MagicMock()
        mock_response.status_code = 200
        mock_response.json.return_value = {
            "data": [{"url": "https://example.com/image1.png"}]
        }

        with patch("httpx.AsyncClient.post", new_callable=AsyncMock) as mock_post:
            mock_post.return_value = mock_response

            urls = await provider.generate(
                task="print_generation",
                prompt="test prompt",
                image_url=None,
                parameters={}
            )

            assert urls == ["https://example.com/image1.png"]

    @pytest.mark.asyncio
    async def test_generate_with_b64(self, provider):
        mock_response = MagicMock()
        mock_response.status_code = 200
        mock_response.json.return_value = {
            "data": [{"b64_json": "base64data"}]
        }

        with patch("httpx.AsyncClient.post", new_callable=AsyncMock) as mock_post:
            mock_post.return_value = mock_response

            urls = await provider.generate(
                task="print_generation",
                prompt="test prompt",
                image_url=None,
                parameters={}
            )

            assert urls == ["data:image/png;base64,base64data"]


class TestCreditManager:
    @pytest.fixture
    def credit_manager(self):
        with patch("app.services.credit_manager.create_client") as mock_create:
            mock_supabase = MagicMock()
            mock_create.return_value = mock_supabase
            manager = CreditManager()
            manager.supabase = mock_supabase
            return manager, mock_supabase

    @pytest.mark.asyncio
    async def test_check_and_reserve_sufficient(self, credit_manager):
        manager, mock_supabase = credit_manager
        mock_supabase.table.return_value.select.return_value.eq.return_value.execute.return_value.data = [
            {"balance": 100}
        ]

        result = await manager.check_and_reserve("job-123", 10, "user-123")
        assert result is True

    @pytest.mark.asyncio
    async def test_check_and_reserve_insufficient(self, credit_manager):
        manager, mock_supabase = credit_manager
        mock_supabase.table.return_value.select.return_value.eq.return_value.execute.return_value.data = [
            {"balance": 5}
        ]

        result = await manager.check_and_reserve("job-123", 10, "user-123")
        assert result is False

    @pytest.mark.asyncio
    async def test_check_and_reserve_no_user(self, credit_manager):
        manager, mock_supabase = credit_manager

        result = await manager.check_and_reserve("job-123", 10, None)
        assert result is True


class TestGenerationSchemas:
    def test_generation_request_valid(self):
        request = GenerationRequest(
            task="sketch_to_render",
            prompt="A beautiful dress",
            model="fal"
        )
        assert request.task == "sketch_to_render"
        assert request.prompt == "A beautiful dress"

    def test_generation_request_invalid_task(self):
        with pytest.raises(ValueError):
            GenerationRequest(
                task="invalid_task",
                prompt="test",
                model="fal"
            )

    def test_generation_request_empty_prompt(self):
        with pytest.raises(ValueError):
            GenerationRequest(
                task="sketch_to_render",
                prompt="",
                model="fal"
            )