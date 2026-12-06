"""OpenRouteService client: round-trip directions + geocoding."""
from dataclasses import dataclass

import httpx

from .cache import Cache


class OrsError(Exception):
    def __init__(self, message: str, status_code: int = 502):
        super().__init__(message)
        self.message = message
        self.status_code = status_code


@dataclass
class RoundTripResult:
    points: list[list[float]]  # [[lat, lon], ...]
    distance_m: float
    ascent_m: float
    descent_m: float


class OrsClient:
    def __init__(self, base_url: str, api_key: str, cache: Cache, timeout: float = 20.0,
                 geocode_base_url: str = "https://api.heigit.org/pelias/v1"):
        headers = {"Accept": "application/json, application/geo+json"}
        if api_key:
            headers["Authorization"] = api_key
        self._api_key = api_key
        self._geocode_url = geocode_base_url.rstrip("/") + "/search"
        self._http = httpx.AsyncClient(base_url=base_url.rstrip("/"), headers=headers, timeout=timeout)
        self._cache = cache

    async def close(self) -> None:
        await self._http.aclose()

    async def round_trip(
        self,
        lat: float,
        lon: float,
        length_m: int,
        seed: int,
        points: int = 4,
        profile: str = "foot-walking",
    ) -> RoundTripResult:
        cache_key = f"ors:rt:{profile}:{lat:.4f}:{lon:.4f}:{length_m}:{points}:{seed}"
        cached = await self._cache.get(cache_key)
        if cached:
            return RoundTripResult(**cached)

        body = {
            "coordinates": [[lon, lat]],
            "options": {"round_trip": {"length": length_m, "points": points, "seed": seed}},
            "elevation": True,
            "instructions": False,
        }
        try:
            resp = await self._http.post(f"/v2/directions/{profile}/geojson", json=body)
        except httpx.HTTPError as exc:
            raise OrsError(f"Routing service unreachable: {exc}", 503) from exc

        if resp.status_code == 429:
            raise OrsError("Routing service rate limit reached, try again in a minute.", 503)
        if resp.status_code in (401, 403):
            raise OrsError("Routing service rejected the API key (check ORS_API_KEY).", 502)
        if resp.status_code == 410:
            raise OrsError("Routing service URL is retired. Set ORS_BASE_URL=https://api.heigit.org/openrouteservice", 502)
        if resp.status_code >= 400:
            raise OrsError(_error_message(resp), 422 if resp.status_code < 500 else 502)

        feature = resp.json()["features"][0]
        props = feature.get("properties", {})
        coords = feature["geometry"]["coordinates"]  # [lon, lat, (ele)]
        result = RoundTripResult(
            points=[[round(c[1], 6), round(c[0], 6)] for c in coords],
            distance_m=float(props.get("summary", {}).get("distance", 0.0)),
            ascent_m=float(props.get("ascent", 0.0)),
            descent_m=float(props.get("descent", 0.0)),
        )
        await self._cache.set(cache_key, result.__dict__)
        return result

    async def geocode(self, text: str, size: int = 5, focus: tuple[float, float] | None = None) -> list[dict]:
        params: dict = {"text": text, "size": size}
        if self._api_key:
            params["api_key"] = self._api_key
        if focus:
            params["focus.point.lat"], params["focus.point.lon"] = focus
        try:
            resp = await self._http.get(self._geocode_url, params=params)
        except httpx.HTTPError as exc:
            raise OrsError(f"Geocoding service unreachable: {exc}", 503) from exc
        if resp.status_code >= 400:
            raise OrsError(_error_message(resp), 502)
        out = []
        for f in resp.json().get("features", []):
            lon, lat = f["geometry"]["coordinates"][:2]
            out.append({"label": f["properties"].get("label", ""), "lat": lat, "lon": lon})
        return out


def _error_message(resp: httpx.Response) -> str:
    try:
        data = resp.json()
        err = data.get("error")
        if isinstance(err, dict):
            return err.get("message", str(err))
        if err:
            return str(err)
    except Exception:
        pass
    return f"Routing service error ({resp.status_code})"
