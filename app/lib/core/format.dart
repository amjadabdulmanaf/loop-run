String formatDistance(double meters) => meters >= 1000
    ? '${(meters / 1000).toStringAsFixed(2)} km'
    : '${meters.round()} m';

/// Rough "24 min" / "1h 05m" style.
String formatDuration(int seconds) {
  final h = seconds ~/ 3600;
  final m = (seconds % 3600) ~/ 60;
  return h > 0 ? '${h}h ${m.toString().padLeft(2, '0')}m' : '$m min';
}

/// Stopwatch style: 5:07 / 1:02:44
String formatClock(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60).toString().padLeft(h > 0 ? 2 : 1, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return h > 0 ? '$h:$m:$s' : '$m:$s';
}

/// Pace in min/km: 5'42"
String formatPace(double? secondsPerKm) {
  if (secondsPerKm == null ||
      !secondsPerKm.isFinite ||
      secondsPerKm <= 0 ||
      secondsPerKm > 60 * 60) {
    return "--'--\"";
  }
  final total = secondsPerKm.round();
  return "${total ~/ 60}'${(total % 60).toString().padLeft(2, '0')}\"";
}

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec'
];
const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

String formatMonth(DateTime d) => _months[d.month - 1];

String formatDateTime(DateTime d) {
  final hh = d.hour.toString().padLeft(2, '0');
  final mm = d.minute.toString().padLeft(2, '0');
  return '${_days[d.weekday - 1]}, ${d.day} ${_months[d.month - 1]} · $hh:$mm';
}
