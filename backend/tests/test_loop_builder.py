import math

import pytest

from app.geo import path_length_m
from app.loop_builder import LoopBuilder, seeds_for, waypoint_count
from app.ors_client import OrsError, RoundTripResult


def circle(lat, lon, length_m, n=60):
    r = length_m / (2 * math.pi)
    dlat = r / 111_195
    dlon = r / (111_195 * math.cos(math.radians(lat)))
    pts = [[lat + dlat * math.sin(2 * math.pi * i / n) - 0,
            lon + dlon * (math.cos(2 * math.pi * i / n) - 1)] for i in range(n)]
    pts.append(pts[0])
    return pts


class FakeOrs:
    """Returns circles that are `factor` times longer than requested."""

    def __init__(self, factor=1.0, fail=False):
        self.factor = factor
        self.fail = fail
        self.calls = []

    async def round_trip(self, lat, lon, length_m, seed, points=4, profile="foot-walking"):
        self.calls.append((length_m, seed))
        if self.fail:
            raise OrsError("Could not find routable point", 422)
        # vary the shape a bit per seed so candidates are distinct
        pts = circle(lat + seed * 1e-5, lon, length_m * self.factor, n=40 + seed % 20)
        return RoundTripResult(points=pts, distance_m=path_length_m(pts), ascent_m=10, descent_m=10)


async def test_returns_requested_count_within_tolerance():
    b = LoopBuilder(FakeOrs(1.05), tolerance=0.10, max_attempts=3)
    out = await b.build(51.5, -0.12, 2000, count=3)
    assert len(out) == 3
    for c in out:
        assert c.error <= 0.10


async def test_rescales_when_routes_come_back_too_long():
    fake = FakeOrs(1.4)  # ORS overshoots by 40%
    b = LoopBuilder(fake, tolerance=0.10, max_attempts=3)
    out = await b.build(51.5, -0.12, 3000, count=1)
    assert out[0].error <= 0.10
    # second request for a seed should be shorter than the target
    lengths = [l for l, _ in fake.calls]
    assert min(lengths) < 3000


async def test_variant_changes_seeds_and_is_deterministic():
    assert seeds_for(0, 5) == seeds_for(0, 5)
    assert seeds_for(0, 5) != seeds_for(1, 5)


async def test_error_bubbles_up_when_all_fail():
    b = LoopBuilder(FakeOrs(fail=True))
    with pytest.raises(OrsError) as e:
        await b.build(0, 0, 2000)
    assert e.value.status_code == 422


def test_waypoint_count():
    assert waypoint_count(1000) == 3
    assert waypoint_count(5000) == 4
    assert waypoint_count(15000) == 5
