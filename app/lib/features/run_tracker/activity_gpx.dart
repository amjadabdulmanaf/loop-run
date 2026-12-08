import '../../core/format.dart';
import '../../data/run_database.dart';
import 'gpx.dart';

/// Display name used for exports and Strava, e.g. "Morning Run".
String activityTitle(ActivityRecord a) {
  final h = a.startedAt.hour;
  final part = h < 5
      ? 'Night'
      : h < 12
          ? 'Morning'
          : h < 17
              ? 'Afternoon'
              : h < 21
                  ? 'Evening'
                  : 'Night';
  return '$part ${a.mode == 'walk' ? 'Walk' : 'Run'}';
}

/// File name for an exported activity, e.g. "LoopRun_2026-12-08_0715.gpx".
String activityFileName(ActivityRecord a) {
  final t = a.startedAt;
  String two(int v) => v.toString().padLeft(2, '0');
  return 'LoopRun_${t.year}-${two(t.month)}-${two(t.day)}_${two(t.hour)}${two(t.minute)}.gpx';
}

/// GPX 1.1 for a saved activity (every point has a timestamp, as Strava requires).
String activityGpx(ActivityDetail d) {
  final a = d.activity;
  return buildGpx(
    name: '${activityTitle(a)} · ${formatDateTime(a.startedAt)}',
    type: a.mode == 'walk' ? 'walking' : 'running',
    startedAt: a.startedAt,
    points: [
      for (final pt in d.points)
        GpxPoint(
            lat: pt.lat,
            lon: pt.lon,
            time: pt.time,
            ele: pt.altitude,
            segment: pt.segment),
    ],
  );
}
