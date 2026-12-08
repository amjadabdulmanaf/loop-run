import '../run_tracker/engine/geo.dart';

/// A route read from a GPX file (track points preferred, else route points).
class GpxRoute {
  GpxRoute({this.name, required this.points, required this.elevations});
  final String? name;
  final List<GeoPoint> points;
  final List<double?> elevations;

  double get distanceM {
    var d = 0.0;
    for (var i = 1; i < points.length; i++) {
      d += haversineM(points[i - 1], points[i]);
    }
    return d;
  }

  /// Climb with a small noise threshold.
  double get ascentM {
    final e = elevations.whereType<double>().toList();
    var gain = 0.0;
    for (var i = 1; i < e.length; i++) {
      final dz = e[i] - e[i - 1];
      if (dz > 0.5) gain += dz;
    }
    return gain;
  }
}

final _num = r'([-+]?\d+(?:\.\d+)?(?:[eE][-+]?\d+)?)';
final _latRe = RegExp('\\blat\\s*=\\s*["\']$_num["\']');
final _lonRe = RegExp('\\blon\\s*=\\s*["\']$_num["\']');
final _eleRe = RegExp('<ele>\\s*$_num\\s*</ele>');
final _nameRe =
    RegExp(r'<name>\s*(?:<!\[CDATA\[)?([\s\S]*?)(?:\]\]>)?\s*</name>');

/// Dependency-free GPX parser (good enough for files from Strava, Garmin, Komoot…).
GpxRoute parseGpx(String xml) {
  final name = _nameRe.firstMatch(xml)?.group(1)?.trim();
  for (final tag in const ['trkpt', 'rtept']) {
    final re = RegExp('<$tag\\b([^>]*?)(?:/>|>([\\s\\S]*?)</$tag>)');
    final pts = <GeoPoint>[];
    final eles = <double?>[];
    for (final m in re.allMatches(xml)) {
      final attrs = m.group(1) ?? '';
      final lat = double.tryParse(_latRe.firstMatch(attrs)?.group(1) ?? '');
      final lon = double.tryParse(_lonRe.firstMatch(attrs)?.group(1) ?? '');
      if (lat == null || lon == null || lat.abs() > 90 || lon.abs() > 180) {
        continue;
      }
      pts.add(GeoPoint(lat, lon));
      eles.add(
          double.tryParse(_eleRe.firstMatch(m.group(2) ?? '')?.group(1) ?? ''));
    }
    if (pts.length >= 2) {
      return GpxRoute(
          name: (name == null || name.isEmpty) ? null : name,
          points: pts,
          elevations: eles);
    }
  }
  return GpxRoute(name: name, points: const [], elevations: const []);
}
