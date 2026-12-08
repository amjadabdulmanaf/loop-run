from app.config import get_settings


def test_ors_url_from_env(monkeypatch):
    monkeypatch.setenv("ORS_BASE_URL", "http://ors:8082/ors")
    get_settings.cache_clear()
    try:
        assert get_settings().ors_base_url == "http://ors:8082/ors"
    finally:
        get_settings.cache_clear()


def test_defaults_use_heigit():
    get_settings.cache_clear()
    try:
        s = get_settings()
        assert s.ors_base_url == "https://api.heigit.org/openrouteservice"
        assert s.geocode_base_url == "https://api.heigit.org/pelias/v1"
    finally:
        get_settings.cache_clear()
