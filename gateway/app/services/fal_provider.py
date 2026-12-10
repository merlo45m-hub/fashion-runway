import httpx
import os
from typing import Optional
from app.config import settings


class FalProvider:
    def __init__(self):
        self.api_key = settings.fal_api_key or os.getenv("FAL_API_KEY")
        self.base_url = "https://fal.run/fal-ai"

    async def generate(
        self,
        task: str,
        prompt: str,
        image_url: Optional[str],
        parameters: dict,
    ) -> list[str]:
        endpoint = self._get_endpoint(task)
        payload = self._build_payload(task, prompt, image_url, parameters)

        async with httpx.AsyncClient(timeout=120.0) as client:
            headers = {
                "Authorization": f"Key {self.api_key}",
                "Content-Type": "application/json",
            }

            response = await client.post(
                f"{self.base_url}/{endpoint}",
                json=payload,
                headers=headers,
            )

            if response.status_code != 200:
                raise Exception(f"fal.ai error: {response.status_code} - {response.text}")

            result = response.json()
            return self._extract_urls(result)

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

        if image_url:
            return {
                "prompt": base_prompt,
                "image_url": image_url,
                **parameters,
            }
        else:
            return {
                "prompt": base_prompt,
                **parameters,
            }

    def _enhance_prompt(self, task: str, prompt: str) -> str:
        enhancements = {
            "sketch_to_render": "Professional fashion design rendering, photorealistic, high detail, studio lighting, 8k",
            "print_generation": "Seamless fabric pattern, tileable, repeatable, fashion textile design, high resolution",
            "recolor": "Color variation of fashion design, maintain original structure, professional recoloring",
            "model_preview": "Fashion model wearing garment, runway photography, professional lighting, editorial quality",
        }
        enhancement = enhancements.get(task, "")
        return f"{prompt}, {enhancement}" if enhancement else prompt

    def _extract_urls(self, result: dict) -> list[str]:
        urls = []

        if "images" in result:
            for img in result["images"]:
                if "url" in img:
                    urls.append(img["url"])

        if "image" in result and "url" in result["image"]:
            urls.append(result["image"]["url"])

        if "output" in result and isinstance(result["output"], dict):
            if "url" in result["output"]:
                urls.append(result["output"]["url"])

        return urls if urls else [str(result)]