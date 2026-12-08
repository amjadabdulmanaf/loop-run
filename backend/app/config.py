from functools import lru_cache

from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", extra="ignore")

    ors_api_key: str = ""
    ors_base_url: str = "https://api.heigit.org/openrouteservice"
    geocode_base_url: str = "https://api.heigit.org/pelias/v1"
    redis_url: str = ""  # empty = no cache
    cache_ttl_seconds: int = 86400
    length_tolerance: float = 0.10
    max_attempts: int = 3
    http_timeout_seconds: float = 20.0
    simplify_tolerance_m: float = 3.0  # geometry sent to the app

    # Pace used for estimated duration (seconds per km)
    run_pace_s_per_km: int = 360   # 6:00 /km
    walk_pace_s_per_km: int = 720  # 12:00 /km


@lru_cache
def get_settings() -> Settings:
    return Settings()
