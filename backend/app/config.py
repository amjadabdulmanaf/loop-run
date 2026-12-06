from functools import lru_cache

from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", extra="ignore")

    ors_api_key: str = ""
    # api.openrouteservice.org was retired on 2026-09-28; HeiGIT's unified API replaced it.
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


LEGACY_HOST = "api.openrouteservice.org"


@lru_cache
def get_settings() -> Settings:
    s = Settings()
    # Old .env files / Render env vars may still point at the retired host: upgrade them.
    if LEGACY_HOST in s.ors_base_url:
        s.ors_base_url = "https://api.heigit.org/openrouteservice"
    if LEGACY_HOST in s.geocode_base_url:
        s.geocode_base_url = "https://api.heigit.org/pelias/v1"
    return s
