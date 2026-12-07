from fastapi.testclient import TestClient

from app import main
from tests.test_loop_builder import FakeOrs
from app.loop_builder import LoopBuilder


def test_loop_endpoint_with_fake_ors():
    with TestClient(main.app) as client:
        main.app.state.builder = LoopBuilder(FakeOrs(1.02))
        r = client.post("/routes/loop", json={"lat": 12.97, "lon": 77.59, "distance_m": 2000, "mode": "walk"})
        assert r.status_code == 200, r.text
        data = r.json()
        assert len(data["options"]) == 3
        opt = data["options"][0]
        assert opt["points"][0] == opt["points"][-1]
        assert opt["est_duration_s"] > 1000  # walking 2 km takes ~24 min


def test_validation_rejects_tiny_distance():
    with TestClient(main.app) as client:
        r = client.post("/routes/loop", json={"lat": 0, "lon": 0, "distance_m": 100})
        assert r.status_code == 422


def test_health():
    with TestClient(main.app) as client:
        r = client.get("/health")
        assert r.status_code == 200
        assert r.json()["status"] == "ok"


def test_privacy_page():
    with TestClient(main.app) as client:
        r = client.get("/privacy")
        assert r.status_code == 200
        assert "text/html" in r.headers["content-type"]
        assert "Privacy Policy" in r.text
