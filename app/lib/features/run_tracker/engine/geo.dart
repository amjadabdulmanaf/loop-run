import 'dart:math' as math;

/// Pure-Dart geometry used by the tracking engine (no Flutter imports, unit-testable).
class GeoPoint {
  const GeoPoint(this.lat, this.lon);
  final double lat;
  final double lon;

  @override
  String toString() =>
      'GeoPoint(${lat.toStringAsFixed(6)}, ${lon.toStringAsFixed(6)})';
}

const double earthRadiusM = 6371000.0;
const double _deg = math.pi / 180;

double haversineM(GeoPoint a, GeoPoint b) {
  final p1 = a.lat * _deg, p2 = b.lat * _deg;
  final dp = p2 - p1, dl = (b.lon - a.lon) * _deg;
  final s1 = math.sin(dp / 2), s2 = math.sin(dl / 2);
  final h = s1 * s1 + math.cos(p1) * math.cos(p2) * s2 * s2;
  return 2 * earthRadiusM * math.asin(math.min(1.0, math.sqrt(h)));
}

class RouteMatch {
  const RouteMatch(this.distanceM, this.alongM);

  /// Distance from the point to the route.
  final double distanceM;

  /// Distance along the route of the closest point.
  final double alongM;
}

/// Projects GPS points onto a planned route (local flat-earth projection,
/// accurate to well under 1 m for running-sized routes).
class RouteMatcher {
  RouteMatcher(List<GeoPoint> route) : points = List.unmodifiable(route) {
    if (route.length < 2) {
      throw ArgumentError('A route needs at least 2 points');
    }
    _lat0 = route.first.lat;
    _lon0 = route.first.lon;
    _ky = earthRadiusM * _deg;
    _kx = _ky * math.cos(_lat0 * _deg);
    _x = [for (final p in route) (p.lon - _lon0) * _kx];
    _y = [for (final p in route) (p.lat - _lat0) * _ky];
    _cum = List<double>.filled(route.length, 0);
    for (var i = 1; i < route.length; i++) {
      final dx = _x[i] - _x[i - 1], dy = _y[i] - _y[i - 1];
      _cum[i] = _cum[i - 1] + math.sqrt(dx * dx + dy * dy);
    }
  }

  final List<GeoPoint> points;
  late final double _lat0, _lon0, _kx, _ky;
  late final List<double> _x, _y, _cum;

  double get lengthM => _cum.last;

  /// Closest point on the route, optionally restricted to the along-route
  /// window [fromAlong, toAlong] (used so a loop's finish isn't confused with its start).
  RouteMatch? match(GeoPoint p,
      {double fromAlong = 0, double toAlong = double.infinity}) {
    final px = (p.lon - _lon0) * _kx, py = (p.lat - _lat0) * _ky;
    var best = double.infinity;
    var bestAlong = 0.0;
    for (var i = 0; i < _x.length - 1; i++) {
      final s0 = _cum[i], s1 = _cum[i + 1];
      if (s1 < fromAlong || s0 > toAlong) continue;
      final ax = _x[i], ay = _y[i];
      final dx = _x[i + 1] - ax, dy = _y[i + 1] - ay;
      final segLen = s1 - s0;
      final l2 = dx * dx + dy * dy;
      var t = l2 == 0 ? 0.0 : ((px - ax) * dx + (py - ay) * dy) / l2;
      final tLo =
          segLen == 0 ? 0.0 : ((fromAlong - s0) / segLen).clamp(0.0, 1.0);
      final tHi = segLen == 0 ? 1.0 : ((toAlong - s0) / segLen).clamp(0.0, 1.0);
      t = t.clamp(tLo, tHi).toDouble();
      final cx = ax + t * dx, cy = ay + t * dy;
      final d = math.sqrt((px - cx) * (px - cx) + (py - cy) * (py - cy));
      if (d < best) {
        best = d;
        bestAlong = s0 + t * segLen;
      }
    }
    return best.isFinite ? RouteMatch(best, bestAlong) : null;
  }

  GeoPoint pointAt(double alongM) {
    final a = alongM.clamp(0.0, lengthM).toDouble();
    var i = 1;
    while (i < _cum.length - 1 && _cum[i] < a) {
      i++;
    }
    final segLen = _cum[i] - _cum[i - 1];
    final f = segLen <= 0 ? 0.0 : (a - _cum[i - 1]) / segLen;
    final p0 = points[i - 1], p1 = points[i];
    return GeoPoint(
        p0.lat + (p1.lat - p0.lat) * f, p0.lon + (p1.lon - p0.lon) * f);
  }

  /// Sub-polyline between two along-route distances.
  List<GeoPoint> slice(double fromM, double toM) {
    final from = fromM.clamp(0.0, lengthM).toDouble();
    final to = toM.clamp(from, lengthM).toDouble();
    final out = <GeoPoint>[pointAt(from)];
    for (var i = 1; i < points.length - 1; i++) {
      if (_cum[i] > from && _cum[i] < to) out.add(points[i]);
    }
    out.add(pointAt(to));
    return out;
  }
}
