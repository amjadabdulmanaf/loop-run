import 'engine/tracking_engine.dart';

/// What the voice coach says (pure Dart, unit-tested).
class VoicePhrases {
  static String km(double meters) {
    final km = meters / 1000;
    final txt = km >= 10 ? km.toStringAsFixed(0) : km.toStringAsFixed(1);
    final clean = txt.endsWith('.0') ? txt.substring(0, txt.length - 2) : txt;
    return clean == '1' ? '1 kilometre' : '$clean kilometres';
  }

  static String duration(Duration d) {
    final h = d.inHours,
        m = d.inMinutes.remainder(60),
        s = d.inSeconds.remainder(60);
    final parts = <String>[
      if (h > 0) '$h ${h == 1 ? 'hour' : 'hours'}',
      if (m > 0) '$m ${m == 1 ? 'minute' : 'minutes'}',
      if (s > 0 && h == 0) '$s ${s == 1 ? 'second' : 'seconds'}',
    ];
    return parts.isEmpty ? '0 seconds' : parts.join(' ');
  }

  static String pace(double? secondsPerKm) {
    if (secondsPerKm == null || !secondsPerKm.isFinite || secondsPerKm <= 0) {
      return '';
    }
    final total = secondsPerKm.round();
    final m = total ~/ 60, s = total % 60;
    final sec = s == 0 ? '' : ' $s';
    return '$m$sec per kilometre';
  }

  static String start({double? loopM, required bool run}) => loopM == null
      ? '${run ? 'Run' : 'Walk'} started.'
      : 'Starting a ${km(loopM)} loop. Let\'s go.';

  static String split(Split s, {double? avgPaceSPerKm}) {
    final kmTxt = s.index == 1 ? '1 kilometre' : '${s.index} kilometres';
    final avg = pace(avgPaceSPerKm);
    return '$kmTxt. Split ${pace(s.duration.inSeconds.toDouble())}.${avg.isEmpty ? '' : ' Average $avg.'}';
  }

  static String finish(
      {required double meters,
      required Duration moving,
      double? avgPaceSPerKm,
      required bool run}) {
    final avg = pace(avgPaceSPerKm);
    return '${run ? 'Run' : 'Walk'} complete. ${km(meters)} in ${duration(moving)}.'
        '${avg.isEmpty ? '' : ' Average pace $avg.'}';
  }

  static const offRoute = 'You are off route. Head back to the line.';
  static const backOnRoute = 'Back on route.';
  static const halfway = 'Halfway there. Keep it up.';
  static const loopDone = 'Loop complete. Great work.';
  static const loopDoneFinishing =
      'Loop complete. Great work. Finishing in 10 seconds.';
  static const paused = 'Paused.';
  static const resumed = 'Resumed.';
  static const autoPaused = 'Auto paused.';
}
