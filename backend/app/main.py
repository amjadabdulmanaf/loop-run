import logging
from contextlib import asynccontextmanager
from pathlib import Path

from fastapi import FastAPI, HTTPException, Query
from fastapi.middleware.cors import CORSMiddleware
from fastapi.middleware.gzip import GZipMiddleware
from fastapi.responses import HTMLResponse

from .cache import Cache
from .config import get_settings
from .geo import simplify
from .loop_builder import LoopBuilder
from .ors_client import OrsClient, OrsError
from .schemas import GeocodeResult, LoopOption, LoopRequest, LoopResponse

logging.basicConfig(level=logging.INFO)
settings = get_settings()
PRIVACY_HTML = (Path(__file__).parent / "privacy.html").read_text(encoding="utf-8")


@asynccontextmanager
async def lifespan(app: FastAPI):
    cache = Cache(settings.redis_url, settings.cache_ttl_seconds)
    ors = OrsClient(settings.ors_base_url, settings.ors_api_key, cache, settings.http_timeout_seconds,
                    geocode_base_url=settings.geocode_base_url)
    app.state.cache = cache
    app.state.ors = ors
    app.state.builder = LoopBuilder(ors, settings.length_tolerance, settings.max_attempts)
    yield
    await ors.close()
    await cache.close()


app = FastAPI(title="LoopRun route API", version="1.0.0", lifespan=lifespan)
app.add_middleware(CORSMiddleware, allow_origins=["*"], allow_methods=["*"], allow_headers=["*"])
app.add_middleware(GZipMiddleware, minimum_size=1000)


@app.get("/health")
async def health():
    return {
        "status": "ok",
        "cache": await app.state.cache.ping(),
        "ors_base_url": settings.ors_base_url,
        "geocode_base_url": settings.geocode_base_url,
        "ors_key_set": bool(settings.ors_api_key),
    }


@app.get("/privacy", response_class=HTMLResponse, include_in_schema=False)
async def privacy():
    """Public privacy policy, linked from the app and the Google Play listing."""
    return HTMLResponse(PRIVACY_HTML)


@app.post("/routes/loop", response_model=LoopResponse)
async def build_loop(req: LoopRequest):
    try:
        cands = await app.state.builder.build(req.lat, req.lon, req.distance_m, req.count, req.variant)
    except OrsError as exc:
        raise HTTPException(status_code=exc.status_code, detail=exc.message)

    pace = settings.run_pace_s_per_km if req.mode == "run" else settings.walk_pace_s_per_km
    options = [
        LoopOption(
            id=f"{req.variant}-{c.seed}",
            seed=c.seed,
            distance_m=round(c.route.distance_m, 1),
            target_m=req.distance_m,
            ascent_m=round(c.route.ascent_m, 1),
            descent_m=round(c.route.descent_m, 1),
            est_duration_s=int(c.route.distance_m / 1000 * pace),
            overlap_ratio=round(c.overlap, 3),
            score=round(c.score, 4),
            points=simplify(c.route.points, settings.simplify_tolerance_m),
        )
        for c in cands
    ]
    return LoopResponse(start=[req.lat, req.lon], target_m=req.distance_m, mode=req.mode,
                        variant=req.variant, options=options)


@app.get("/geocode", response_model=list[GeocodeResult])
async def geocode(
    q: str = Query(..., min_length=2),
    lat: float | None = None,
    lon: float | None = None,
):
    focus = (lat, lon) if lat is not None and lon is not None else None
    try:
        return await app.state.ors.geocode(q, focus=focus)
    except OrsError as exc:
        raise HTTPException(status_code=exc.status_code, detail=exc.message)
