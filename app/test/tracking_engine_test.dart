import 'package:flutter_test/flutter_test.dart';
import 'package:looprun/features/run_tracker/engine/geo.dart';
import 'package:looprun/features/run_tracker/engine/tracking_engine.dart';

const lat0 = 12.9716, lon0 = 77.5946;
const mPerDegLat = 111195.0;

/// Point `north` metres north and `east` metres east of the origin.
GeoPoint at(double north, [double east = 0]) {
  final mPerDegLon = mPerDegLat * 0.97446; // cos(12.97°)
  return GeoPoint(lat0 + north / mPerDegLat, lon0 + east / mPerDegLon);
}

class Harness {
  Harness(
      {List<GeoPoint>? route, TrackingConfig config = const TrackingConfig()}) {
    engine = TrackingEngine(route: route, config: config, clock: () => now);
  }
  DateTime now = DateTime(2026, 1, 1, 7);
  late final TrackingEngine engine;

  /// Feed one fix per second at `p`, advancing the clock.
  void fix(GeoPoint p, {double accuracy = 5, double speed = -1}) {
    now = now.add(const Duration(seconds: 1));
    engine.addFix(LocationFix(
        lat: p.lat, lon: p.lon, time: now, accuracy: accuracy, speed: speed));
  }

  /// Run north in a straight line at `mps` for `seconds`, starting at `fromM`.
  double runNorth(double fromM, double mps, int seconds, {double east = 0}) {
    var pos = fromM;
    for (var i = 0; i < seconds; i++) {
      pos += mps;
      fix(at(pos, east), speed: mps);
    }
    return pos;
  }
}

void main() {
  group('distance & time', () {
    test('steady run accumulates distance and moving time', () {
      final h = Harness()..engine.start();
      h.fix(at(0));
      h.runNorth(0, 3, 100);
      final s = h.engine.snapshot;
      expect(s.distanceM, closeTo(300, 3));
      expect(s.movingTime.inSeconds, closeTo(101, 1));
      expect(s.avgPaceSPerKm, closeTo(101 / 0.3, 15));
      expect(s.currentPaceSPerKm, closeTo(333, 15)); // 3 m/s = 5:33 /km
    });

    test('inaccurate fixes are ignored', () {
      final h = Harness()..engine.start();
      h.fix(at(0));
      h.fix(at(50), accuracy: 60);
      h.fix(at(100), accuracy: 80);
      expect(h.engine.snapshot.distanceM, 0);
    });

    test('GPS jumps are ignored', () {
      final h = Harness()..engine.start();
      h.fix(at(0));
      h.fix(at(3), speed: 3);
      h.fix(at(503), speed: 3); // 500 m in 1 s
      h.fix(at(6), speed: 3);
      expect(h.engine.snapshot.distanceM, closeTo(6, 0.5));
    });

    test('recovers when the anchor itself was a bad fix', () {
      final h = Harness()..engine.start();
      h.fix(at(0));
      h.fix(at(400)); // single spike: rejected
      h.fix(at(3), speed: 3);
      h.fix(at(6), speed: 3);
      expect(h.engine.snapshot.distanceM, closeTo(6, 0.5));
      // now simulate a wrong anchor: three consistent fixes 200 m away
      h.fix(at(206), speed: 3);
      h.fix(at(209), speed: 3);
      h.fix(at(212), speed: 3);
      h.fix(at(215), speed: 3);
      expect(h.engine.snapshot.distanceM,
          closeTo(9, 1)); // re-anchored, jump not counted
    });

    test('standing still with jitter adds ~no distance', () {
      final h = Harness(config: const TrackingConfig(autoPause: false))
        ..engine.start();
      h.fix(at(0));
      const jitter = [1.5, -1.2, 2.0, -0.8, 1.1, -1.9, 0.6, -1.4, 1.8, -0.5];
      for (var i = 0; i < 60; i++) {
        h.fix(at(jitter[i % 10], jitter[(i + 3) % 10]), speed: 0.1);
      }
      expect(h.engine.snapshot.distanceM, lessThan(5));
    });

    test('splits every kilometre', () {
      final splits = <Split>[];
      final h = Harness()..engine.start();
      h.engine.onSplit = splits.add;
      h.fix(at(0));
      h.runNorth(0, 4, 520); // 2080 m
      expect(splits.map((s) => s.index), [1, 2]);
      expect(splits.first.duration.inSeconds,
          closeTo(251, 3)); // 1000 m / 4 m/s (+1 s first fix)
      expect(splits[1].duration.inSeconds, closeTo(250, 3));
    });
  });

  group('pause', () {
    test('auto-pause stops the clock and resumes on movement', () {
      final changes = <bool>[];
      final h = Harness()..engine.start();
      h.engine.onAutoPauseChanged = changes.add;
      h.fix(at(0));
      var pos = h.runNorth(0, 3, 60);
      final movingBefore = h.engine.movingTime;
      for (var i = 0; i < 40; i++) {
        h.fix(at(pos), speed: 0); // waiting at a traffic light
      }
      expect(h.engine.status, RunStatus.autoPaused);
      // only ~moving time before the stop counts (slow stretch is subtracted)
      expect(h.engine.movingTime.inSeconds, closeTo(movingBefore.inSeconds, 2));
      pos = h.runNorth(pos, 3, 30);
      expect(h.engine.status, RunStatus.running);
      expect(changes, [true, false]);
      expect(h.engine.snapshot.distanceM, closeTo(270, 5));
    });

    test('manual pause ignores the gap and starts a new segment', () {
      final h = Harness()..engine.start();
      h.fix(at(0));
      h.runNorth(0, 3, 20); // 60 m
      h.engine.pause();
      h.runNorth(60, 3, 20); // moved 60 m while paused (e.g. walked back)
      h.engine.resume();
      h.fix(at(500));
      h.runNorth(500, 3, 20);
      final s = h.engine.snapshot;
      expect(s.distanceM, closeTo(120, 3));
      expect(h.engine.points.map((p) => p.segment).toSet().length, 2);
      expect(s.movingTime.inSeconds, closeTo(42, 2));
    });
  });

  group('route', () {
    test('progress follows the route and off-route triggers after a delay', () {
      final route = [for (var m = 0; m <= 1000; m += 50) at(m.toDouble())];
      final changes = <bool>[];
      final h = Harness(route: route)..engine.start();
      h.engine.onOffRouteChanged = changes.add;
      h.fix(at(0));
      var pos = h.runNorth(0, 4, 100); // 400 m on route
      expect(h.engine.snapshot.progress, closeTo(0.4, 0.02));
      expect(h.engine.snapshot.offRoute, isFalse);

      pos = h.runNorth(pos, 4, 5, east: 60); // drift 60 m east, < 8 s
      expect(h.engine.snapshot.offRoute, isFalse);
      pos = h.runNorth(pos, 4, 10, east: 60);
      expect(h.engine.snapshot.offRoute, isTrue);
      expect(h.engine.snapshot.offRouteM, closeTo(60, 2));

      h.runNorth(pos, 4, 3); // back on the line
      expect(h.engine.snapshot.offRoute, isFalse);
      expect(changes, [true, false]);
    });

    test('loop start does not count as finished', () {
      // square loop 250 m per side, starting/ending at origin
      final route = <GeoPoint>[
        for (var m = 0; m <= 250; m += 25) at(m.toDouble(), 0),
        for (var m = 25; m <= 250; m += 25) at(250, m.toDouble()),
        for (var m = 225; m >= 0; m -= 25) at(m.toDouble(), 250),
        for (var m = 225; m >= 0; m -= 25) at(0, m.toDouble()),
      ];
      final h = Harness(route: route)..engine.start();
      h.fix(at(0));
      h.runNorth(0, 3, 10); // 30 m along the first side
      expect(h.engine.snapshot.progress, closeTo(30 / 1000, 0.01));
    });

    test('loop complete fires once, when back at the start', () {
      final route = <GeoPoint>[
        for (var m = 0; m <= 250; m += 25) at(m.toDouble(), 0),
        for (var m = 25; m <= 250; m += 25) at(250, m.toDouble()),
        for (var m = 225; m >= 0; m -= 25) at(m.toDouble(), 250),
        for (var m = 225; m >= 0; m -= 25) at(0, m.toDouble()),
      ];
      var fired = 0;
      final h = Harness(route: route)..engine.start();
      h.engine.onLoopComplete = () => fired++;
      h.fix(at(0));
      // walk the square at 3 m/s
      final path = <GeoPoint>[
        for (var m = 3; m <= 250; m += 3) at(m.toDouble(), 0),
        for (var m = 3; m <= 250; m += 3) at(250, m.toDouble()),
        for (var m = 247; m >= 0; m -= 3) at(m.toDouble(), 250),
      ];
      for (final p in path) {
        h.fix(p, speed: 3);
      }
      expect(fired, 0); // three sides done, far from the start
      expect(h.engine.loopComplete, isFalse);
      for (var m = 247; m >= 0; m -= 3) {
        h.fix(at(0, m.toDouble()), speed: 3);
      }
      expect(fired, 1);
      expect(h.engine.loopComplete, isTrue);
      for (var m = 3; m <= 30; m += 3) {
        h.fix(at(m.toDouble(), 0), speed: 3); // keeps going: no second event
      }
      expect(fired, 1);
    });
  });

  group('RouteMatcher', () {
    test('slice returns the walked part of the route', () {
      final m = RouteMatcher([at(0), at(100), at(200)]);
      expect(m.lengthM, closeTo(200, 0.5));
      final s = m.slice(50, 150);
      expect(s.length, 3);
      expect(haversineM(s.first, at(50)), lessThan(0.5));
      expect(haversineM(s.last, at(150)), lessThan(0.5));
    });
  });
}
