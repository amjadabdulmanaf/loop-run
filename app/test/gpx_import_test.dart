import 'package:flutter_test/flutter_test.dart';
import 'package:looprun/features/route_planner/gpx_import.dart';
import 'package:looprun/features/run_tracker/gpx.dart';

void main() {
  test('parses track points with elevation and attribute order variations', () {
    const xml = '''<?xml version="1.0"?>
<gpx><trk><name><![CDATA[Lake loop]]></name><trkseg>
  <trkpt lat="12.9700" lon="77.5900"><ele>900</ele><time>2026-01-01T00:00:00Z</time></trkpt>
  <trkpt lon='77.5900' lat='12.9800'><ele>910.5</ele></trkpt>
  <trkpt lat="12.9800" lon="77.6000"/>
</trkseg></trk></gpx>''';
    final r = parseGpx(xml);
    expect(r.name, 'Lake loop');
    expect(r.points.length, 3);
    expect(r.points[1].lat, 12.98);
    expect(r.elevations, [900, 910.5, null]);
    expect(r.ascentM, closeTo(10.5, 0.01));
    expect(r.distanceM, closeTo(1112 + 1083, 30));
  });

  test('falls back to route points', () {
    const xml =
        '<gpx><rte><rtept lat="1" lon="2"/><rtept lat="1.001" lon="2"/></rte></gpx>';
    expect(parseGpx(xml).points.length, 2);
  });

  test('round-trips our own exported GPX', () {
    final t0 = DateTime.utc(2026);
    final out = buildGpx(name: 'x', type: 'running', startedAt: t0, points: [
      GpxPoint(lat: 10, lon: 20, time: t0, ele: 5),
      GpxPoint(lat: 10.001, lon: 20, time: t0, ele: 6),
    ]);
    final r = parseGpx(out);
    expect(r.points.length, 2);
    expect(r.elevations, [5.0, 6.0]);
  });

  test('empty for garbage', () {
    expect(parseGpx('<html>nope</html>').points, isEmpty);
  });
}
