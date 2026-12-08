import 'package:flutter/material.dart';

import '../theme.dart';

/// Start point marker with radar-style pulsing rings.
class PulsingMarker extends StatefulWidget {
  const PulsingMarker(
      {super.key, this.color = AppColors.lime, this.size = 80, this.icon});

  final Color color;
  final double size;
  final IconData? icon;

  @override
  State<PulsingMarker> createState() => _PulsingMarkerState();
}

class _PulsingMarkerState extends State<PulsingMarker>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 2000))
    ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, __) => Stack(alignment: Alignment.center, children: [
          for (final offset in const [0.0, 0.5]) _ring((_c.value + offset) % 1),
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              color: widget.color,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 3),
              boxShadow: [
                BoxShadow(
                    color: widget.color.withValues(alpha: 0.6), blurRadius: 14)
              ],
            ),
            child: widget.icon == null
                ? null
                : Icon(widget.icon, size: 10, color: Colors.black),
          ),
        ]),
      ),
    );
  }

  Widget _ring(double t) {
    final d = 22 + (widget.size - 22) * Curves.easeOut.transform(t);
    return Container(
      width: d,
      height: d,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: widget.color.withValues(alpha: (1 - t) * 0.18),
        border: Border.all(
            color: widget.color.withValues(alpha: (1 - t) * 0.7), width: 1.5),
      ),
    );
  }
}
