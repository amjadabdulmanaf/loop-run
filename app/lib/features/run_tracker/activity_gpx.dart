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

/// GPX 1.1 for a saved activity (every point has a timestamp, as Strava requires).
String activityGpx(ActivityDetail d) {
  final a = d.activity;
  return buildGpx(
    name: '${activityTitle(a)} · ${formatDateTime(a.startedAt)}',
    type: a.mode == 'walk' ? 'walking' : 'running',
    startedAt: a.startedAt,
    points: [
      for (final pt in d.points)
        GpxPoint(lat: pt.lat, lon: pt.lon, time: pt.time, ele: pt.altitude, segment: pt.segment),
    ],
  );
}
