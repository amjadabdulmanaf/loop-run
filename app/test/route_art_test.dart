import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:looprun/data/run_database.dart';
import 'package:looprun/features/share_card/route_art.dart';

/// A straight walk north of [meters], one point every 10 m.
ActivityDetail _walk(double meters) {
  final t0 = DateTime(2026, 1, 1, 7);
  return ActivityDetail(
    ActivityRecord(
      id: 1,
      startedAt: t0,
      endedAt: t0,
      mode: 'walk',
      status: 'done',
      distanceM: meters,
      movingS: 600,
      elapsedS: 600,
      targetM: null,
      routeDistanceM: null,
      progress: 0,
    ),
    [
      for (var m = 0.0; m <= meters; m += 10)
        StoredPoint(t0.add(Duration(seconds: m ~/ 1)), 12.97 + m / 110540,
            77.59, null, 0),
    ],
    const [],
  );
}

double _length(List<List<Offset>> segs) {
  var total = 0.0;
  for (final s in segs) {
    for (var i = 1; i < s.length; i++) {
      total += (s[i] - s[i - 1]).distance;
    }
  }
  return total;
}

void main() {
  test('full track is kept when the start is not hidden', () {
    final art = RouteArt.fromActivity(_walk(1000), hideStart: false);
    expect(_length(art.track), closeTo(1000, 1));
  });

  test('hiding the start trims 200 m from each end', () {
    final art = RouteArt.fromActivity(_walk(1000), hideStart: true);
    expect(_length(art.track), closeTo(600, 1));
  });

  test('short activities trim proportionally (20% each end)', () {
    final art = RouteArt.fromActivity(_walk(500), hideStart: true);
    expect(_length(art.track), closeTo(300, 1));
  });
}
