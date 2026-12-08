import 'package:flutter_test/flutter_test.dart';
import 'package:looprun/core/tile_sources.dart';

void main() {
  // Tests run without --dart-define=CARTO_KEY, so the chain is: osm -> osm-hot.
  final ts = TileSources.instance;
  setUp(ts.retry);

  test('starts with OpenStreetMap when no CARTO key', () {
    expect(ts.current.id, 'osm');
    expect(ts.current.allowPrefetch, isFalse);
    expect(ts.current.darken, isTrue);
  });

  test('network errors never trigger a fallback (offline)', () {
    for (var i = 0; i < 10; i++) {
      ts.reportFailure('osm', reason: 'network error');
    }
    expect(ts.current.id, 'osm');
    expect(ts.allFailed, isFalse);
  });

  test('repeated HTTP errors fall back, then report all failed', () {
    for (var i = 0; i < 3; i++) {
      ts.reportFailure('osm', httpStatus: 403, reason: 'HTTP 403');
    }
    expect(ts.current.id, 'osm-hot');
    for (var i = 0; i < 3; i++) {
      ts.reportFailure('osm-hot', httpStatus: 418, reason: 'HTTP 418');
    }
    expect(ts.allFailed, isTrue);
    expect(ts.lastError, 'HTTP 418');
  });

  test('a working server is not abandoned for a few 404s', () {
    ts.select(0, working: true); // the startup probe found osm working
    for (var i = 0; i < 5; i++) {
      ts.reportFailure('osm', httpStatus: 404, reason: 'HTTP 404');
    }
    expect(ts.current.id, 'osm');
  });

  test('reports from an old source are ignored after switching', () {
    for (var i = 0; i < 3; i++) {
      ts.reportFailure('osm', httpStatus: 403, reason: 'x');
    }
    expect(ts.current.id, 'osm-hot');
    for (var i = 0; i < 5; i++) {
      ts.reportFailure('osm', httpStatus: 403, reason: 'late');
    }
    expect(ts.current.id, 'osm-hot');
    expect(ts.allFailed, isFalse);
  });

  test('Settings explains a build without a CARTO key', () {
    expect(ts.usingFallback, isTrue);
    expect(ts.statusText, contains('no CARTO_KEY'));
  });

  test('close-up zoom failures never trigger a fallback', () {
    ts.select(0, working: false); // e.g. the startup probe timed out
    for (var i = 0; i < 10; i++) {
      ts.reportFailure('osm', httpStatus: 404, zoom: 20, reason: 'HTTP 404');
    }
    expect(ts.current.id, 'osm');
    for (var i = 0; i < 3; i++) {
      ts.reportFailure('osm', httpStatus: 403, zoom: 12, reason: 'HTTP 403');
    }
    expect(ts.current.id, 'osm-hot'); // a real outage still falls back
  });
}
