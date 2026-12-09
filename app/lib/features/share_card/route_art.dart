import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/painting.dart';

import '../../data/run_database.dart';

/// Route geometry for the share poster, projected to metres on a flat plane.
///
/// No map tiles: the loop itself is the artwork. That keeps the image sharp,
/// needs no map credits and shows no street names.
class RouteArt {
  const RouteArt({required this.track, required this.planned});

  /// Recorded track, one polyline per segment (split at manual pauses).
  final List<List<Offset>> track;

  /// Planned loop (empty for free runs).
  final List<Offset> planned;

  bool get isEmpty => track.every((s) => s.length < 2) && planned.length < 2;

  /// [hideStart] trims the first and last stretch of the track and the loop
  /// (200 m, or less on short activities) so the start point - usually the
  /// runner's home - can't be read from the image.
  factory RouteArt.fromActivity(ActivityDetail d, {required bool hideStart}) {
    final lats = [
      for (final p in d.points) p.lat,
      for (final r in d.activity.route) r[0],
    ];
    if (lats.isEmpty) return const RouteArt(track: [], planned: []);
    final lat0 = lats.reduce((a, b) => a + b) / lats.length;
    final kx = 111320 * math.cos(lat0 * math.pi / 180);
    const ky = 110540.0;
    Offset project(double lat, double lon) => Offset(lon * kx, -lat * ky);

    final segments = <List<Offset>>[];
    int? seg;
    for (final p in d.points) {
      if (p.segment != seg) {
        segments.add(<Offset>[]);
        seg = p.segment;
      }
      segments.last.add(project(p.lat, p.lon));
    }
    final planned = [for (final r in d.activity.route) project(r[0], r[1])];

    if (!hideStart) return RouteArt(track: segments, planned: planned);
    return RouteArt(
      track: _trim(segments, _privacyCut(_length(segments))),
      planned: _trim([planned], _privacyCut(_length([planned])))
          .expand((s) => s)
          .toList(),
    );
  }

  static double _privacyCut(double total) => math.min(200.0, total * 0.2);

  static double _length(List<List<Offset>> segs) {
    var total = 0.0;
    for (final s in segs) {
      for (var i = 1; i < s.length; i++) {
        total += (s[i] - s[i - 1]).distance;
      }
    }
    return total;
  }

  /// Removes [cut] metres from the start and from the end of the polylines.
  static List<List<Offset>> _trim(List<List<Offset>> segs, double cut) {
    final total = _length(segs);
    if (cut <= 0 || total <= 2 * cut) return cut <= 0 ? segs : const [];
    final from = cut, to = total - cut;
    final out = <List<Offset>>[];
    var walked = 0.0;
    for (final s in segs) {
      final kept = <Offset>[];
      for (var i = 1; i < s.length; i++) {
        final a = s[i - 1], b = s[i];
        final len = (b - a).distance;
        final start = walked, end = walked + len;
        walked = end;
        if (end <= from || start >= to || len == 0) continue;
        final t0 = math.max(0.0, (from - start) / len);
        final t1 = math.min(1.0, (to - start) / len);
        final p0 = Offset.lerp(a, b, t0)!, p1 = Offset.lerp(a, b, t1)!;
        if (kept.isEmpty || kept.last != p0) kept.add(p0);
        kept.add(p1);
      }
      if (kept.length >= 2) out.add(kept);
    }
    return out;
  }
}

/// Draws [RouteArt] fitted into the canvas: faint planned loop, glowing track.
class RouteArtPainter extends CustomPainter {
  RouteArtPainter(
      {required this.art,
      required this.accent,
      required this.accent2,
      required this.showEnds});

  final RouteArt art;
  final Color accent;
  final Color accent2;
  final bool showEnds;

  @override
  void paint(Canvas canvas, Size size) {
    final all = [for (final s in art.track) ...s, ...art.planned];
    if (all.length < 2) return;
    var minX = all.first.dx, maxX = minX, minY = all.first.dy, maxY = minY;
    for (final p in all) {
      minX = math.min(minX, p.dx);
      maxX = math.max(maxX, p.dx);
      minY = math.min(minY, p.dy);
      maxY = math.max(maxY, p.dy);
    }
    final w = math.max(maxX - minX, 1.0), h = math.max(maxY - minY, 1.0);
    final pad = size.shortestSide * 0.08;
    final scale =
        math.min((size.width - 2 * pad) / w, (size.height - 2 * pad) / h);
    final dx = (size.width - w * scale) / 2, dy = (size.height - h * scale) / 2;
    Offset map(Offset p) =>
        Offset(dx + (p.dx - minX) * scale, dy + (p.dy - minY) * scale);

    Path path(List<Offset> pts) {
      final pa = Path()..moveTo(map(pts.first).dx, map(pts.first).dy);
      for (final p in pts.skip(1)) {
        final m = map(p);
        pa.lineTo(m.dx, m.dy);
      }
      return pa;
    }

    Paint line(double width) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final unit = size.shortestSide / 100; // stroke widths scale with the poster

    if (art.planned.length >= 2) {
      canvas.drawPath(
          path(art.planned), line(unit * 0.9)..color = const Color(0x33FFFFFF));
    }

    final segs = [
      for (final s in art.track)
        if (s.length >= 2) path(s)
    ];
    final shader = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [accent, accent2],
    ).createShader(Offset.zero & size);
    for (final s in segs) {
      canvas.drawPath(
          s,
          line(unit * 4.2)
            ..color = accent.withValues(alpha: 0.28)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, unit * 2.2));
    }
    for (final s in segs) {
      canvas.drawPath(s, line(unit * 1.6)..shader = shader);
    }

    if (showEnds && art.track.isNotEmpty && art.track.first.isNotEmpty) {
      final start = map(art.track.first.first);
      canvas.drawCircle(
          start, unit * 2.4, Paint()..color = accent.withValues(alpha: 0.3));
      canvas.drawCircle(
          start, unit * 1.5, Paint()..color = const Color(0xFFFFFFFF));
      canvas.drawCircle(start, unit * 0.8, Paint()..color = accent);
    }
  }

  @override
  bool shouldRepaint(covariant RouteArtPainter old) =>
      old.art != art ||
      old.accent != accent ||
      old.accent2 != accent2 ||
      old.showEnds != showEnds;
}
