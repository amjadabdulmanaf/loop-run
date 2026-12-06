"""Small geometry helpers (no external deps)."""
from math import asin, cos, radians, sin, sqrt

EARTH_RADIUS_M = 6_371_000.0


def haversine_m(lat1: float, lon1: float, lat2: float, lon2: float) -> float:
    p1, p2 = radians(lat1), radians(lat2)
    dp, dl = p2 - p1, radians(lon2 - lon1)
    a = sin(dp / 2) ** 2 + cos(p1) * cos(p2) * sin(dl / 2) ** 2
    return 2 * EARTH_RADIUS_M * asin(sqrt(a))


def path_length_m(points: list[list[float]]) -> float:
    """points: [[lat, lon], ...]"""
    return sum(
        haversine_m(a[0], a[1], b[0], b[1]) for a, b in zip(points, points[1:])
    )


def overlap_ratio(points: list[list[float]], precision: int = 5) -> float:
    """Fraction of the path length on segments that are traversed more than once.

    Routing engines return the same OSM node coordinates when a street is used
    twice, so rounding to ~1 m and comparing undirected segments is enough.
    """
    if len(points) < 2:
        return 0.0

    def key(a, b):
        pa = (round(a[0], precision), round(a[1], precision))
        pb = (round(b[0], precision), round(b[1], precision))
        return (pa, pb) if pa <= pb else (pb, pa)

    segments = [(key(a, b), haversine_m(a[0], a[1], b[0], b[1])) for a, b in zip(points, points[1:])]
    counts: dict = {}
    for k, _ in segments:
        counts[k] = counts.get(k, 0) + 1

    total = sum(d for _, d in segments)
    if total == 0:
        return 0.0
    repeated = sum(d for k, d in segments if counts[k] > 1)
    return repeated / total


def simplify(points: list[list[float]], tolerance_m: float = 3.0) -> list[list[float]]:
    """Douglas-Peucker simplification in metres (local equirectangular projection).

    Keeps first/last point; typically removes 60-80% of routing vertices while
    staying within `tolerance_m` of the original line.
    """
    if len(points) < 3:
        return points
    from math import cos, radians

    lat0 = radians(points[0][0])
    k = EARTH_RADIUS_M * 3.141592653589793 / 180.0
    xy = [(p[1] * k * cos(lat0), p[0] * k) for p in points]

    def seg_dist(p, a, b):
        (px, py), (ax, ay), (bx, by) = p, a, b
        dx, dy = bx - ax, by - ay
        if dx == 0 and dy == 0:
            return ((px - ax) ** 2 + (py - ay) ** 2) ** 0.5
        t = max(0.0, min(1.0, ((px - ax) * dx + (py - ay) * dy) / (dx * dx + dy * dy)))
        cx, cy = ax + t * dx, ay + t * dy
        return ((px - cx) ** 2 + (py - cy) ** 2) ** 0.5

    keep = [False] * len(points)
    keep[0] = keep[-1] = True
    stack = [(0, len(points) - 1)]
    while stack:
        s, e = stack.pop()
        best, idx = 0.0, -1
        for i in range(s + 1, e):
            d = seg_dist(xy[i], xy[s], xy[e])
            if d > best:
                best, idx = d, i
        if idx != -1 and best > tolerance_m:
            keep[idx] = True
            stack.append((s, idx))
            stack.append((idx, e))
    return [p for p, k_ in zip(points, keep) if k_]
