from app.config import get_settings


def test_legacy_ors_url_is_upgraded(monkeypatch):
    monkeypatch.setenv("ORS_BASE_URL", "https://api.openrouteservice.org")
    get_settings.cache_clear()
    try:
        s = get_settings()
        assert s.ors_base_url == "https://api.heigit.org/openrouteservice"
        assert s.geocode_base_url == "https://api.heigit.org/pelias/v1"
    finally:
        get_settings.cache_clear()


def test_selfhosted_url_untouched(monkeypatch):
    monkeypatch.setenv("ORS_BASE_URL", "http://ors:8082/ors")
    get_settings.cache_clear()
    try:
        assert get_settings().ors_base_url == "http://ors:8082/ors"
    finally:
        get_settings.cache_clear()
