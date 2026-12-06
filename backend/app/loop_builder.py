"""Builds approximate-distance loop routes on top of ORS round_trip.

Strategy
1. Derive deterministic seeds from `variant` (so the same request hits the cache
   and "shuffle" = variant + 1).
2. For each seed, ask ORS for a round trip of the target length. If the result is
   outside the tolerance, rescale the requested length and retry.
3. Score each candidate (length error + penalty for doubled-back streets),
   drop near-duplicates, return the best `count`.
"""
import asyncio
import random
from dataclasses import dataclass
from typing import Protocol

from .geo import overlap_ratio
from .ors_client import OrsError, RoundTripResult

OVERLAP_WEIGHT = 0.6
EXTRA_CANDIDATES = 2  # generate a few more than requested, keep the best


class RoundTripProvider(Protocol):
    async def round_trip(self, lat: float, lon: float, length_m: int, seed: int,
                         points: int = 4, profile: str = "foot-walking") -> RoundTripResult: ...


@dataclass
class Candidate:
    seed: int
    route: RoundTripResult
    error: float      # |actual - target| / target
    overlap: float

    @property
    def score(self) -> float:
        return self.error + OVERLAP_WEIGHT * self.overlap


def waypoint_count(target_m: int) -> int:
    """More ORS 'points' gives rounder loops on longer distances."""
    if target_m < 3000:
        return 3
    if target_m < 8000:
        return 4
    return 5


def seeds_for(variant: int, n: int) -> list[int]:
    rng = random.Random(variant)
    return rng.sample(range(0, 10_000), n)


class LoopBuilder:
    def __init__(self, ors: RoundTripProvider, tolerance: float = 0.10, max_attempts: int = 3):
        self.ors = ors
        self.tolerance = tolerance
        self.max_attempts = max_attempts

    async def build(self, lat: float, lon: float, target_m: int, count: int = 3,
                    variant: int = 0) -> list[Candidate]:
        seeds = seeds_for(variant, count + EXTRA_CANDIDATES)
        results = await asyncio.gather(
            *(self._candidate(lat, lon, target_m, s) for s in seeds),
            return_exceptions=True,
        )
        candidates = [r for r in results if isinstance(r, Candidate)]
        if not candidates:
            # Surface the first real error (e.g. "point not routable")
            err = next((r for r in results if isinstance(r, OrsError)), None)
            if err:
                raise err
            first = next((r for r in results if isinstance(r, Exception)), None)
            raise OrsError(f"Could not build a loop here: {first}", 502)

        candidates.sort(key=lambda c: c.score)
        return _dedupe(candidates)[:count]

    async def _candidate(self, lat: float, lon: float, target_m: int, seed: int) -> Candidate:
        points = waypoint_count(target_m)
        request_len = target_m
        best: Candidate | None = None

        for _ in range(self.max_attempts):
            route = await self.ors.round_trip(lat, lon, int(request_len), seed, points=points)
            actual = route.distance_m or 1.0
            cand = Candidate(
                seed=seed,
                route=route,
                error=abs(actual - target_m) / target_m,
                overlap=overlap_ratio(route.points),
            )
            if best is None or cand.error < best.error:
                best = cand
            if cand.error <= self.tolerance:
                break
            # Rescale and clamp so a weird result can't explode the next request
            request_len = request_len * target_m / actual
            request_len = max(target_m * 0.4, min(target_m * 2.0, request_len))

        assert best is not None
        return best


def _dedupe(cands: list[Candidate]) -> list[Candidate]:
    """Drop candidates that are basically the same loop (same distance & shape)."""
    kept: list[Candidate] = []
    for c in cands:
        sig = set(map(tuple, c.route.points[:: max(1, len(c.route.points) // 20)]))
        dup = False
        for k in kept:
            ksig = set(map(tuple, k.route.points[:: max(1, len(k.route.points) // 20)]))
            same_len = abs(c.route.distance_m - k.route.distance_m) < 25
            similar = len(sig & ksig) / max(1, len(sig | ksig)) > 0.7
            if same_len and similar:
                dup = True
                break
        if not dup:
            kept.append(c)
    return kept
