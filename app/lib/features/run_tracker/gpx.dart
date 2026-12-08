/// Minimal GPX 1.1 writer (pure Dart). Strava, Garmin Connect, Komoot etc. import this.
class GpxPoint {
  const GpxPoint(
      {required this.lat,
      required this.lon,
      required this.time,
      this.ele,
      this.segment = 0});
  final double lat;
  final double lon;
  final DateTime time;
  final double? ele;
  final int segment;
}

String _esc(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&apos;');

String buildGpx({
  required String name,
  required String type, // running | walking
  required DateTime startedAt,
  required List<GpxPoint> points,
}) {
  final b = StringBuffer()
    ..writeln('<?xml version="1.0" encoding="UTF-8"?>')
    ..writeln(
        '<gpx version="1.1" creator="LoopRun" xmlns="http://www.topografix.com/GPX/1/1" '
        'xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" '
        'xsi:schemaLocation="http://www.topografix.com/GPX/1/1 http://www.topografix.com/GPX/1/1/gpx.xsd">')
    ..writeln(
        '  <metadata><name>${_esc(name)}</name><time>${startedAt.toUtc().toIso8601String()}</time></metadata>')
    ..writeln('  <trk>')
    ..writeln('    <name>${_esc(name)}</name>')
    ..writeln('    <type>${_esc(type)}</type>');

  int? seg;
  for (final p in points) {
    if (p.segment != seg) {
      if (seg != null) b.writeln('    </trkseg>');
      b.writeln('    <trkseg>');
      seg = p.segment;
    }
    b.write(
        '      <trkpt lat="${p.lat.toStringAsFixed(7)}" lon="${p.lon.toStringAsFixed(7)}">');
    if (p.ele != null) b.write('<ele>${p.ele!.toStringAsFixed(1)}</ele>');
    b.writeln('<time>${p.time.toUtc().toIso8601String()}</time></trkpt>');
  }
  if (seg != null) b.writeln('    </trkseg>');
  b
    ..writeln('  </trk>')
    ..writeln('</gpx>');
  return b.toString();
}
