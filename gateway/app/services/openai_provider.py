import httpx
import os
import logging
import base64
from typing import Optional
from app.config import settings

logger = logging.getLogger(__name__)


class OpenAIProvider:
    def __init__(self):
        self.api_key = settings.openai_api_key or os.getenv("OPENAI_API_KEY")
        if not self.api_key:
            raise ValueError("OPENAI_API_KEY not configured")
        self.base_url = "https://api.openai.com/v1"
        self.max_retries = 3
        self.retry_delay = 2.0

    async def generate(
        self,
        task: str,
        prompt: str,
        image_url: Optional[str],
        parameters: dict,
    ) -> list[str]:
        endpoint = self._get_endpoint(task)
        payload = self._build_payload(task, prompt, image_url, parameters)

        last_error = None
        for attempt in range(self.max_retries):
            try:
                async with httpx.AsyncClient(timeout=180.0) as client:
                    headers = {
                        "Authorization": f"Bearer {self.api_key}",
                        "Content-Type": "application/json",
                    }

                    response = await client.post(
                        f"{self.base_url}/{endpoint}",
                        json=payload,
                        headers=headers,
                    )

                    if response.status_code == 200:
                        result = response.json()
                        urls = self._extract_urls(result)
                        if urls:
                            return urls
                        else:
                            raise Exception("No images returned from OpenAI")
                    elif response.status_code == 429:
                        wait_time = self.retry_delay * (attempt + 1)
                        logger.warning(f"Rate limited, waiting {wait_time}s before retry")
                        await self._sleep(wait_time)
                        continue
                    else:
                        raise Exception(f"OpenAI error: {response.status_code} - {response.text}")

            except httpx.TimeoutException:
                last_error = "Request timed out"
                logger.warning(f"Timeout on attempt {attempt + 1}/{self.max_retries}")
            except Exception as e:
                last_error = str(e)
                logger.warning(f"Error on attempt {attempt + 1}/{self.max_retries}: {e}")

            if attempt < self.max_retries - 1:
                await self._sleep(self.retry_delay * (attempt + 1))

        raise Exception(f"Failed after {self.max_retries} attempts: {last_error}")

    async def _sleep(self, seconds: float):
        import asyncio
        await asyncio.sleep(seconds)

    def _get_endpoint(self, task: str) -> str:
        mapping = {
            "sketch_to_render": "images/edits",
            "print_generation": "images/generations",
            "recolor": "images/edits",
            "model_preview": "images/generations",
        }
        return mapping.get(task, "images/generations")

    def _build_payload(self, task: str, prompt: str, image_url: Optional[str], parameters: dict) -> dict:
        base_prompt = self._enhance_prompt(task, prompt)

        if task in ["sketch_to_render", "recolor"] and image_url:
            return {
                "model": "gpt-image-1",
                "prompt": base_prompt,
                "image": image_url,
                "n": parameters.get("n", 1),
                "size": parameters.get("size", "1024x1024"),
                "quality": parameters.get("quality", "high"),
            }
        else:
            return {
                "model": "gpt-image-1",
                "prompt": base_prompt,
                "n": parameters.get("n", 1),
                "size": parameters.get("size", "1024x1024"),
                "quality": parameters.get("quality", "high"),
            }

    def _enhance_prompt(self, task: str, prompt: str) -> str:
        enhancements = {
            "sketch_to_render": "Professional fashion design rendering, photorealistic, high detail, studio lighting, fashion photography",
            "print_generation": "Seamless fabric pattern, tileable, repeatable, fashion textile design, high resolution, vector style",
            "recolor": "Color variation of fashion design, maintain original structure and details, professional recoloring, preserve texture",
            "model_preview": "Fashion model wearing garment, runway photography, professional lighting, editorial quality, high fashion",
        }
        enhancement = enhancements.get(task, "")
        return f"{prompt}, {enhancement}" if enhancement else prompt

    def _extract_urls(self, result: dict) -> list[str]:
        urls = []
        if "data" in result and isinstance(result["data"], list):
            for item in result["data"]:
                if isinstance(item, dict):
                    if "url" in item:
                        urls.append(item["url"])
                    elif "b64_json" in item:
                        urls.append(f"data:image/png;base64,{item['b64_json']}")
        return urls