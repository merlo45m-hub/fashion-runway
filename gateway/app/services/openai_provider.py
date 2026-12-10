import httpx
import os
from typing import Optional
from app.config import settings


class OpenAIProvider:
    def __init__(self):
        self.api_key = settings.openai_api_key or os.getenv("OPENAI_API_KEY")
        self.base_url = "https://api.openai.com/v1"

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
                "Authorization": f"Bearer {self.api_key}",
                "Content-Type": "application/json",
            }

            response = await client.post(
                f"{self.base_url}/{endpoint}",
                json=payload,
                headers=headers,
            )

            if response.status_code != 200:
                raise Exception(f"OpenAI error: {response.status_code} - {response.text}")

            result = response.json()
            return self._extract_urls(result)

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
            "sketch_to_render": "Professional fashion design rendering, photorealistic, high detail, studio lighting",
            "print_generation": "Seamless fabric pattern, tileable, repeatable, fashion textile design",
            "recolor": "Color variation of fashion design, maintain original structure",
            "model_preview": "Fashion model wearing garment, runway photography, editorial quality",
        }
        enhancement = enhancements.get(task, "")
        return f"{prompt}, {enhancement}" if enhancement else prompt

    def _extract_urls(self, result: dict) -> list[str]:
        urls = []
        if "data" in result:
            for item in result["data"]:
                if "url" in item:
                    urls.append(item["url"])
        return urls