import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';

/// The LoopRun mark: a running-track loop that draws itself.
/// [repeat] = a comet chasing around the track (used as a loader).
class AnimatedLoopLogo extends StatefulWidget {
  const AnimatedLoopLogo({
    super.key,
    this.size = 48,
    this.repeat = false,
    this.duration = const Duration(milliseconds: 1400),
    this.color = AppColors.lime,
    this.onDrawn,
  });

  final double size;
  final bool repeat;
  final Duration duration;
  final Color color;
  final VoidCallback? onDrawn;

  @override
  State<AnimatedLoopLogo> createState() => _AnimatedLoopLogoState();
}

class _AnimatedLoopLogoState extends State<AnimatedLoopLogo>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: widget.duration);

  @override
  void initState() {
    super.initState();
    if (widget.repeat) {
      _c.repeat();
    } else {
      _c.forward().whenComplete(() => widget.onDrawn?.call());
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: SizedBox(
        width: widget.size,
        height: widget.size * 0.62,
        child:
            CustomPaint(painter: _LoopPainter(_c, widget.color, widget.repeat)),
      ),
    );
  }
}

class _LoopPainter extends CustomPainter {
  _LoopPainter(this.anim, this.color, this.repeat) : super(repaint: anim);

  final Animation<double> anim;
  final Color color;
  final bool repeat;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.height * 0.16;
    final rect = Rect.fromLTWH(
        stroke / 2, stroke / 2, size.width - stroke, size.height - stroke);
    final path = Path()
      ..addRRect(
          RRect.fromRectAndRadius(rect, Radius.circular(rect.height / 2)));
    final metric = path.computeMetrics().first;
    final len = metric.length;

    Paint line(Color c) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;

    canvas.drawPath(path, line(color.withValues(alpha: 0.16)));

    double head;
    if (repeat) {
      final start = len * anim.value;
      final seg = len * 0.38;
      final end = start + seg;
      canvas.drawPath(
          metric.extractPath(start, math.min(end, len)), line(color));
      if (end > len) {
        canvas.drawPath(metric.extractPath(0, end - len), line(color));
      }
      head = end % len;
    } else {
      final t = Curves.easeInOutCubic.transform(anim.value);
      head = len * t;
      canvas.drawPath(metric.extractPath(0, head), line(color));
    }
    final tan = metric.getTangentForOffset(head);
    if (tan != null) {
      canvas.drawCircle(
          tan.position, stroke * 0.95, Paint()..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(covariant _LoopPainter old) =>
      old.color != color || old.repeat != repeat;
}
