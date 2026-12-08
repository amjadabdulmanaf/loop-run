import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../core/format.dart';
import '../../../core/theme.dart';
import '../engine/tracking_engine.dart';

/// Glass card at the top of the run screen with the live numbers.
class StatsPanel extends StatelessWidget {
  const StatsPanel({super.key, required this.snapshot, required this.accent});

  final RunSnapshot snapshot;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final s = snapshot;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(children: [
              _StatusPill(status: s.status),
              const Spacer(),
              _GpsBars(accuracy: s.accuracyM),
            ]),
            const SizedBox(height: 10),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              TweenAnimationBuilder<double>(
                tween: Tween(end: s.distanceM / 1000),
                duration: const Duration(milliseconds: 900),
                curve: Curves.easeOutCubic,
                builder: (_, v, __) =>
                    Text(v.toStringAsFixed(2), style: AppText.display(72)),
              ),
              Padding(
                padding: const EdgeInsets.only(left: 6, bottom: 10),
                child: Text('km',
                    style: AppText.display(22,
                        color: AppColors.textSecondary,
                        weight: FontWeight.w500)),
              ),
            ]),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                  child:
                      _Metric(label: 'TIME', value: formatClock(s.movingTime))),
              Expanded(
                  child: _Metric(
                      label: 'PACE',
                      value: formatPace(s.currentPaceSPerKm),
                      color: accent)),
              Expanded(
                  child: _Metric(
                      label: 'AVG PACE', value: formatPace(s.avgPaceSPerKm))),
            ]),
            if (s.routeLengthM != null) ...[
              const SizedBox(height: 14),
              _LoopProgress(
                  progress: s.progress,
                  remainingM: s.routeLengthM! - s.routeDoneM,
                  color: accent),
            ],
          ]),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric(
      {required this.label,
      required this.value,
      this.color = AppColors.textPrimary});
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: AppText.label()),
      const SizedBox(height: 6),
      AnimatedSwitcher(
        duration: const Duration(milliseconds: 200),
        transitionBuilder: (c, a) => FadeTransition(opacity: a, child: c),
        child: Text(value,
            key: ValueKey(value), style: AppText.display(22, color: color)),
      ),
    ]);
  }
}

class _LoopProgress extends StatelessWidget {
  const _LoopProgress(
      {required this.progress, required this.remainingM, required this.color});
  final double progress;
  final double remainingM;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Text('LOOP ${(progress * 100).round()}%',
            style: AppText.label(color: color)),
        const Spacer(),
        Text(
            '${formatDistance(remainingM.clamp(0, double.infinity).toDouble())} to go',
            style: AppText.label()),
      ]),
      const SizedBox(height: 8),
      ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: SizedBox(
          height: 8,
          child: Stack(children: [
            const Positioned.fill(
                child: ColoredBox(color: AppColors.surfaceHigh)),
            TweenAnimationBuilder<double>(
              tween: Tween(end: progress),
              duration: const Duration(milliseconds: 800),
              curve: Curves.easeOutCubic,
              builder: (_, v, __) => FractionallySizedBox(
                widthFactor: v.clamp(0.0, 1.0),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                        colors: [color.withValues(alpha: 0.6), color]),
                  ),
                ),
              ),
            ),
          ]),
        ),
      ),
    ]);
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status});
  final RunStatus status;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (status) {
      RunStatus.running => ('RECORDING', AppColors.lime),
      RunStatus.paused => ('PAUSED', AppColors.coral),
      RunStatus.autoPaused => ('AUTO-PAUSED', AppColors.cyan),
      RunStatus.finished => ('FINISHED', AppColors.textSecondary),
      RunStatus.idle => ('READY', AppColors.textSecondary),
    };
    Widget dot = Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle));
    if (status == RunStatus.running) {
      dot = dot
          .animate(onPlay: (c) => c.repeat(reverse: true))
          .fade(begin: 1, end: 0.25, duration: 700.ms)
          .scaleXY(begin: 1, end: 0.7, duration: 700.ms);
    }
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        dot,
        const SizedBox(width: 8),
        Text(label, style: AppText.label(color: color)),
      ]),
    );
  }
}

/// GPS signal quality from horizontal accuracy.
class _GpsBars extends StatelessWidget {
  const _GpsBars({required this.accuracy});
  final double? accuracy;

  @override
  Widget build(BuildContext context) {
    final a = accuracy;
    final level = a == null ? 0 : (a <= 8 ? 3 : (a <= 20 ? 2 : 1));
    final color = level >= 3
        ? AppColors.lime
        : (level == 2 ? AppColors.cyan : AppColors.coral);
    return Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text('GPS', style: AppText.label()),
          const SizedBox(width: 6),
          for (var i = 1; i <= 3; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              margin: const EdgeInsets.only(left: 2),
              width: 4,
              height: 4.0 + i * 4,
              decoration: BoxDecoration(
                color: i <= level ? color : AppColors.surfaceHigh,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
        ]);
  }
}
