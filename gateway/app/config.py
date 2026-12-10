from pydantic_settings import BaseSettings
from typing import List
import os


class Settings(BaseSettings):
    gateway_host: str = "0.0.0.0"
    gateway_port: int = 8000
    gateway_env: str = "development"

    supabase_url: str
    supabase_anon_key: str
    supabase_service_role_key: str

    fal_api_key: str = ""
    openai_api_key: str = ""

    app_store_shared_secret: str = ""
    app_bundle_id: str = "com.atelierai.app"

    jwt_secret_key: str
    jwt_algorithm: str = "HS256"
    access_token_expire_minutes: int = 30

    allowed_origins: List[str] = [
        "https://atelierai.app",
        "http://localhost:3000",
    ]

    class Config:
        env_file = ".env"
        env_file_encoding = "utf-8"
        case_sensitive = False


settings = Settings()