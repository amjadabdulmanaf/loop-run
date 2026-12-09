import 'package:flutter/material.dart';

/// The LoopRun track mark (running track + white runner dot), drawn in one
/// colour for small places like the "Flex this loop" pill and screen title.
class LoopMark extends StatelessWidget {
  const LoopMark({super.key, this.color = Colors.black, this.width = 24});

  final Color color;
  final double width;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: width,
        height: width * 2 / 3,
        child: CustomPaint(painter: _LoopMarkPainter(color)),
      );
}

class _LoopMarkPainter extends CustomPainter {
  const _LoopMarkPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.height * 0.19;
    final r = size.height / 2 - stroke / 2;
    final track = RRect.fromRectAndRadius(
      Rect.fromLTWH(
          stroke / 2, stroke / 2, size.width - stroke, size.height - stroke),
      Radius.circular(r),
    );
    canvas.drawRRect(
        track,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..color = color);
    // runner dot on the top-right bend
    final dot = Offset(size.width - r * 0.75, r * 0.45 + stroke / 2);
    canvas.drawCircle(dot, stroke * 1.2, Paint()..color = color);
    canvas.drawCircle(dot, stroke * 0.77, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant _LoopMarkPainter old) => old.color != color;
}
