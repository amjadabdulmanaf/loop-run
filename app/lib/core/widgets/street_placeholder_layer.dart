import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';

/// Draws a believable gray street network under the real map tiles, so the map
/// never looks empty while tiles load (or offline with nothing cached).
///
/// It's a jittered grid: every intersection is nudged pseudo-randomly and
/// streets connect neighbouring intersections; every 5th/4th line is a wider
/// main road and some side streets are left out. Everything is defined in world
/// coordinates, so the pattern pans and zooms with the map and is stable.
class StreetPlaceholderLayer extends StatelessWidget {
  const StreetPlaceholderLayer({super.key});

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size.infinite,
          painter: _StreetPainter(camera.pixelOrigin, camera.zoom),
        ),
      ),
    );
  }
}

class _StreetPainter extends CustomPainter {
  _StreetPainter(this.origin, this.zoom);

  final Offset origin;
  final double zoom;

  static const _land = Color(0xFF34363B); // matches the gray-styled map land
  static const _minor = Color(0xFF44464B);
  static const _major = Color(0xFF515358);
  static const double _refZoom = 16;
  static const double _block = 120; // block size in world pixels at zoom 16

  /// Deterministic pseudo-random value in [0, 1) for a grid cell.
  static double _rand(int i, int j, int salt) {
    var h = (i * 374761393 + j * 668265263 + salt * 2246822519) & 0xFFFFFFFF;
    h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF;
    h ^= h >> 16;
    return (h & 0xFFFF) / 65536.0;
  }

  /// Intersection (i, j) in reference-zoom world pixels.
  static Offset _node(int i, int j) => Offset(
        i * _block + (_rand(i, j, 1) - 0.5) * _block * 0.45,
        j * _block + (_rand(i, j, 2) - 0.5) * _block * 0.45,
      );

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = _land);

    final s = math.pow(2, zoom - _refZoom).toDouble(); // reference world -> screen
    if (_block * s < 12) return; // zoomed far out: plain land colour

    final minor = Paint()
      ..color = _minor
      ..strokeCap = StrokeCap.round
      ..strokeWidth = (6 * s).clamp(1.0, 16.0);
    final major = Paint()
      ..color = _major
      ..strokeCap = StrokeCap.round
      ..strokeWidth = (11 * s).clamp(2.0, 28.0);

    final x0 = origin.dx / s, y0 = origin.dy / s;
    final w = size.width / s, h = size.height / s;
    Offset toScreen(Offset p) => Offset((p.dx - x0) * s, (p.dy - y0) * s);

    final i0 = (x0 / _block).floor() - 1, i1 = ((x0 + w) / _block).ceil() + 1;
    final j0 = (y0 / _block).floor() - 1, j1 = ((y0 + h) / _block).ceil() + 1;

    // Side streets first, main roads on top.
    for (final mainPass in const [false, true]) {
      for (var i = i0; i <= i1; i++) {
        for (var j = j0; j <= j1; j++) {
          final a = toScreen(_node(i, j));
          final eastWestMain = j % 4 == 0;
          if (eastWestMain == mainPass && (eastWestMain || _rand(i, j, 3) >= 0.2)) {
            canvas.drawLine(a, toScreen(_node(i + 1, j)), eastWestMain ? major : minor);
          }
          final northSouthMain = i % 5 == 0;
          if (northSouthMain == mainPass && (northSouthMain || _rand(i, j, 4) >= 0.2)) {
            canvas.drawLine(a, toScreen(_node(i, j + 1)), northSouthMain ? major : minor);
          }
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _StreetPainter old) => old.origin != origin || old.zoom != zoom;
}
