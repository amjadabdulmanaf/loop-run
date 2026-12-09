import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets/brand_mark.dart';
import '../../data/run_database.dart';
import '../run_tracker/activity_gpx.dart';
import 'route_art.dart';

enum ShareFormat {
  story(Size(360, 640), 'Story'),
  square(Size(360, 360), 'Square');

  const ShareFormat(this.size, this.label);

  /// Logical size; exported at 3x (1080 x 1920 / 1080 x 1080).
  final Size size;
  final String label;
}

/// Accent colour choices: line gradient start -> end.
class ShareAccent {
  const ShareAccent(this.from, this.to);
  final Color from;
  final Color to;

  static const all = [
    ShareAccent(AppColors.lime, AppColors.mint),
    ShareAccent(AppColors.coral, Color(0xFFFFC94A)),
    ShareAccent(AppColors.cyan, AppColors.violet),
    ShareAccent(AppColors.violet, Color(0xFFFF7AC6)),
    ShareAccent(Color(0xFFFFFFFF), Color(0xFFB8C0CC)),
  ];
}

/// The shareable poster: the loop as artwork, big stats, LoopRun branding.
/// Pure drawing (no map tiles), so it renders instantly and identically offline.
class ShareCard extends StatelessWidget {
  const ShareCard({
    super.key,
    required this.detail,
    required this.format,
    required this.accent,
    required this.art,
    required this.hideStart,
  });

  final ActivityDetail detail;
  final ShareFormat format;
  final ShareAccent accent;
  final RouteArt art;
  final bool hideStart;

  ActivityRecord get _a => detail.activity;
  bool get _loopDone => _a.routeDistanceM != null && _a.progress >= 0.97;

  @override
  Widget build(BuildContext context) {
    return SizedBox.fromSize(
      size: format.size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.bg,
          gradient: RadialGradient(
            center: const Alignment(0, -0.15),
            radius: 0.95,
            colors: [accent.from.withValues(alpha: 0.13), AppColors.bg],
          ),
        ),
        child: Stack(children: [
          const Positioned.fill(child: CustomPaint(painter: _DotGridPainter())),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
            child: format == ShareFormat.story ? _story() : _square(),
          ),
        ]),
      ),
    );
  }

  // ------------------------------------------------------------- layouts

  Widget _story() {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _brandRow(),
      const SizedBox(height: 18),
      Text(activityTitle(_a), style: AppText.display(30)),
      const SizedBox(height: 6),
      Text(formatDateTime(_a.startedAt),
          style: AppText.body(color: AppColors.textSecondary, size: 12)),
      Expanded(child: _artwork()),
      if (_loopDone) ...[_badge(), const SizedBox(height: 12)],
      _bigDistance(64),
      const SizedBox(height: 14),
      _statsRow(),
      if (detail.splits.length >= 2) ...[
        const SizedBox(height: 16),
        _splitBars(),
      ],
      const SizedBox(height: 16),
      _footer(),
    ]);
  }

  Widget _square() {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _brandRow(),
      Expanded(child: _artwork()),
      Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(activityTitle(_a), style: AppText.display(17)),
                const SizedBox(height: 6),
                _bigDistance(46),
              ]),
        ),
        const SizedBox(width: 12),
        Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final s in _stats()) ...[
                Text(s.$1,
                    style: AppText.label()
                        .copyWith(fontSize: 8.5, letterSpacing: 1.1)),
                const SizedBox(height: 2),
                Text(s.$2, style: AppText.display(16, weight: FontWeight.w600)),
                const SizedBox(height: 7),
              ],
            ]),
      ]),
    ]);
  }

  // ------------------------------------------------------------- pieces

  Widget _brandRow() {
    return Row(children: [
      SizedBox(
        width: 30,
        height: 30,
        child: CustomPaint(painter: BrandMarkPainter(glow: 0.6)),
      ),
      const SizedBox(width: 8),
      Text('LoopRun', style: AppText.display(17)),
      const Spacer(),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: accent.from.withValues(alpha: 0.6)),
        ),
        child: Text(_a.mode == 'walk' ? 'WALK' : 'RUN',
            style: AppText.label(color: accent.from).copyWith(fontSize: 9.5)),
      ),
    ]);
  }

  Widget _artwork() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: CustomPaint(
        size: Size.infinite,
        painter: RouteArtPainter(
            art: art,
            accent: accent.from,
            accent2: accent.to,
            showEnds: !hideStart),
      ),
    );
  }

  Widget _bigDistance(double size) {
    final km = _a.distanceM / 1000;
    return Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          ShaderMask(
            shaderCallback: (r) =>
                LinearGradient(colors: [accent.from, accent.to])
                    .createShader(r),
            child: Text(km.toStringAsFixed(2),
                style: AppText.display(size, color: Colors.white)),
          ),
          const SizedBox(width: 6),
          Text('km',
              style: AppText.display(size * 0.36,
                  color: AppColors.textSecondary, weight: FontWeight.w500)),
        ]);
  }

  List<(String, String)> _stats() {
    final climb = elevationGainM(detail.points);
    return [
      ('TIME', formatClock(Duration(seconds: _a.movingS))),
      ('AVG PACE', '${formatPace(_a.avgPaceSPerKm)} /km'),
      if (_a.routeDistanceM != null)
        ('LOOP', '${(_a.progress * 100).round()}%')
      else if (climb >= 5)
        ('CLIMB', '${climb.round()} m'),
    ];
  }

  Widget _statsRow() {
    return Row(children: [
      for (final s in _stats())
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(s.$1, style: AppText.label().copyWith(fontSize: 9.5)),
            const SizedBox(height: 4),
            Text(s.$2, style: AppText.display(20, weight: FontWeight.w600)),
          ]),
        ),
    ]);
  }

  /// One bar per km, taller = faster; the fastest km uses the accent colour.
  Widget _splitBars() {
    final splits = detail.splits.length > 21
        ? detail.splits.sublist(0, 21)
        : detail.splits;
    final times = [for (final s in splits) s.durationS];
    final fastest = times.reduce(math.min), slowest = times.reduce(math.max);
    return SizedBox(
      height: 38,
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (final s in splits)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: FractionallySizedBox(
                heightFactor: slowest == fastest
                    ? 0.8
                    : 0.35 +
                        0.65 * (slowest - s.durationS) / (slowest - fastest),
                alignment: Alignment.bottomCenter,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(3),
                    color: s.durationS == fastest
                        ? accent.from
                        : Colors.white.withValues(alpha: 0.18),
                  ),
                ),
              ),
            ),
          ),
      ]),
    );
  }

  Widget _badge() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: accent.from.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text('LOOP COMPLETE ✓',
          style: AppText.label(color: accent.from).copyWith(fontSize: 9.5)),
    );
  }

  Widget _footer() {
    return Row(children: [
      Expanded(
        child: Text('Planned & tracked with LoopRun',
            style: AppText.body(color: AppColors.textSecondary, size: 10.5)),
      ),
      Text('loop · run · repeat',
          style: AppText.label(color: accent.from).copyWith(fontSize: 8.5)),
    ]);
  }
}

/// Subtle dot grid behind the poster ("map paper" feel without a map).
class _DotGridPainter extends CustomPainter {
  const _DotGridPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0x0FFFFFFF);
    const step = 18.0;
    for (var y = step / 2; y < size.height; y += step) {
      for (var x = step / 2; x < size.width; x += step) {
        canvas.drawCircle(Offset(x, y), 0.9, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DotGridPainter oldDelegate) => false;
}
