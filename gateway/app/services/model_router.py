from app.config import settings


class ModelRouter:
    def __init__(self):
        self.providers = {
            "sketch_to_render": ["fal", "openai"],
            "print_generation": ["fal", "openai"],
            "recolor": ["fal", "openai"],
            "model_preview": ["fal", "openai"],
        }

    def resolve_provider(self, task: str, requested_model: str) -> str:
        available = self.providers.get(task, ["fal"])

        if requested_model == "fal" and "fal" in available:
            return "fal"
        if requested_model == "openai" and "openai" in available:
            return "openai"

        return available[0]

    def get_available_models(self, task: str) -> list[str]:
        return self.providers.get(task, ["fal"])