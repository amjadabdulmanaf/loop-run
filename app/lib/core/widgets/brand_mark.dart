import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../theme.dart';

/// The LoopRun mark exactly as on the app icon / system splash: a running
/// track (stadium) with a lime->mint stroke covering part of it, the rest a
/// faint track, and a white "runner" dot at the head.
///
/// [head] is where the runner is (0..1 around the track, starting bottom-centre
/// and going left/up/right); [length] is how much of the track behind the runner
/// is lit. The static icon pose is head 0.8, length 0.8.
class BrandMarkPainter extends CustomPainter {
  BrandMarkPainter({this.head = 0.8, this.length = 0.8, this.glow = 1.0});

  final double head;
  final double length;
  final double glow;

  static Path track(Size size, double stroke) {
    final w = size.width - stroke, h = size.width * 0.6 - stroke;
    final cx = size.width / 2, cy = size.height / 2;
    final r = h / 2, half = (w - h) / 2;
    return Path()
      ..moveTo(cx, cy + r)
      ..lineTo(cx - half, cy + r)
      ..arcTo(Rect.fromCircle(center: Offset(cx - half, cy), radius: r),
          math.pi / 2, math.pi, false)
      ..lineTo(cx + half, cy - r)
      ..arcTo(Rect.fromCircle(center: Offset(cx + half, cy), radius: r),
          -math.pi / 2, math.pi, false)
      ..lineTo(cx, cy + r);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.135;
    final metric = track(size, stroke).computeMetrics().first;
    final total = metric.length;

    Path lit() {
      final end = (head % 1) * total;
      final start = end - length.clamp(0.0, 1.0) * total;
      if (start >= 0) return metric.extractPath(start, end);
      return Path()
        ..addPath(metric.extractPath(total + start, total), Offset.zero)
        ..addPath(metric.extractPath(0, end), Offset.zero);
    }

    final bounds = Offset.zero & size;
    final shader = const LinearGradient(
      begin: Alignment.bottomLeft,
      end: Alignment.topRight,
      colors: [AppColors.lime, AppColors.mint],
    ).createShader(bounds);

    Paint stroked(double width) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round;

    // faint full track
    canvas.drawPath(metric.extractPath(0, total),
        stroked(stroke)..color = AppColors.lime.withValues(alpha: 0.16));
    final litPath = lit();
    // soft glow
    if (glow > 0) {
      canvas.drawPath(
        litPath,
        stroked(stroke * 1.6)
          ..color = AppColors.lime.withValues(alpha: 0.30 * glow)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, stroke * 0.6),
      );
    }
    canvas.drawPath(litPath, stroked(stroke)..shader = shader);

    // runner dot with a dark ring
    final tan = metric.getTangentForOffset((head % 1) * total);
    if (tan != null) {
      canvas.drawCircle(
          tan.position, stroke * 0.95, Paint()..color = AppColors.bg);
      canvas.drawCircle(tan.position, stroke * 0.72,
          Paint()..color = const Color(0xFFFFFFFF));
    }
  }

  @override
  bool shouldRepaint(covariant BrandMarkPainter old) =>
      old.head != head || old.length != length || old.glow != glow;
}
