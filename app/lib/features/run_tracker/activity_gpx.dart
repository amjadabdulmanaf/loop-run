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

/// Total climb in metres, from GPS altitude smoothed over 5 points (raw GPS
/// altitude is noisy enough to invent climbs on flat ground).
double elevationGainM(List<StoredPoint> pts) {
  final alts = [
    for (final p in pts)
      if (p.altitude != null) p.altitude!
  ];
  if (alts.length < 5) return 0;
  final smooth = <double>[];
  for (var i = 0; i < alts.length; i++) {
    final lo = (i - 2).clamp(0, alts.length - 1).toInt(),
        hi = (i + 2).clamp(0, alts.length - 1).toInt();
    var sum = 0.0;
    for (var j = lo; j <= hi; j++) {
      sum += alts[j];
    }
    smooth.add(sum / (hi - lo + 1));
  }
  var gain = 0.0;
  for (var i = 1; i < smooth.length; i++) {
    final dz = smooth[i] - smooth[i - 1];
    if (dz > 0) gain += dz;
  }
  return gain;
}

/// File name for an exported activity, e.g. "LoopRun_2026-12-08_0715.gpx".
String activityFileName(ActivityRecord a, {String ext = 'gpx'}) {
  final t = a.startedAt;
  String two(int v) => v.toString().padLeft(2, '0');
  return 'LoopRun_${t.year}-${two(t.month)}-${two(t.day)}_${two(t.hour)}${two(t.minute)}.$ext';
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
