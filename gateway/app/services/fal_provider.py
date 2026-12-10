import httpx
import os
import logging
from typing import Optional
from app.config import settings

logger = logging.getLogger(__name__)


class FalProvider:
    def __init__(self):
        self.api_key = settings.fal_api_key or os.getenv("FAL_API_KEY")
        if not self.api_key:
            raise ValueError("FAL_API_KEY not configured")
        self.base_url = "https://fal.run/fal-ai"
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
                        "Authorization": f"Key {self.api_key}",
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
                            raise Exception("No images returned from fal.ai")
                    elif response.status_code == 429:
                        # Rate limited - wait and retry
                        wait_time = self.retry_delay * (attempt + 1)
                        logger.warning(f"Rate limited, waiting {wait_time}s before retry")
                        await self._sleep(wait_time)
                        continue
                    else:
                        raise Exception(f"fal.ai error: {response.status_code} - {response.text}")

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
            "sketch_to_render": "flux-pro/kontext",
            "print_generation": "flux-pro/kontext",
            "recolor": "flux-pro/kontext",
            "model_preview": "flux-pro/kontext",
        }
        return mapping.get(task, "flux-pro/kontext")

    def _build_payload(self, task: str, prompt: str, image_url: Optional[str], parameters: dict) -> dict:
        base_prompt = self._enhance_prompt(task, prompt)

        # Default parameters for Flux Pro Kontext
        default_params = {
            "num_images": parameters.get("n", 1),
            "image_size": parameters.get("size", "1024x1024"),
            "guidance_scale": parameters.get("guidance_scale", 3.5),
            "num_inference_steps": parameters.get("steps", 28),
            "enable_safety_checker": parameters.get("safety_checker", True),
        }

        if image_url:
            return {
                "prompt": base_prompt,
                "image_url": image_url,
                **default_params,
                **parameters,
            }
        else:
            return {
                "prompt": base_prompt,
                **default_params,
                **parameters,
            }

    def _enhance_prompt(self, task: str, prompt: str) -> str:
        enhancements = {
            "sketch_to_render": "Professional fashion design rendering, photorealistic, high detail, studio lighting, 8k, fashion photography",
            "print_generation": "Seamless fabric pattern, tileable, repeatable, fashion textile design, high resolution, vector style",
            "recolor": "Color variation of fashion design, maintain original structure and details, professional recoloring, preserve texture",
            "model_preview": "Fashion model wearing garment, runway photography, professional lighting, editorial quality, high fashion",
        }
        enhancement = enhancements.get(task, "")
        return f"{prompt}, {enhancement}" if enhancement else prompt

    def _extract_urls(self, result: dict) -> list[str]:
        urls = []

        # Flux Pro Kontext returns images array
        if "images" in result and isinstance(result["images"], list):
            for img in result["images"]:
                if isinstance(img, dict) and "url" in img:
                    urls.append(img["url"])

        # Alternative response formats
        if "image" in result and isinstance(result["image"], dict) and "url" in result["image"]:
            urls.append(result["image"]["url"])

        if "output" in result and isinstance(result["output"], dict):
            if "url" in result["output"]:
                urls.append(result["output"]["url"])
            if "images" in result["output"] and isinstance(result["output"]["images"], list):
                for img in result["output"]["images"]:
                    if isinstance(img, dict) and "url" in img:
                        urls.append(img["url"])

        return urls