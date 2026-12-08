import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/config.dart';
import '../../../core/format.dart';
import '../../../core/theme.dart';
import '../loop_models.dart';

/// Big animated distance read-out + slider (0.5 km steps) + quick presets.
class DistancePicker extends StatelessWidget {
  const DistancePicker(
      {super.key,
      required this.valueKm,
      required this.mode,
      required this.onChanged});

  final double valueKm;
  final TravelMode mode;
  final ValueChanged<double> onChanged;

  static const double minKm = 0.5;
  static const double maxKm = 21;
  static const presets = [1.0, 2.0, 3.0, 5.0, 10.0];

  void _set(double v) {
    final snapped = ((v * 2).round() / 2).clamp(minKm, maxKm).toDouble();
    if (snapped != valueKm) {
      HapticFeedback.selectionClick();
      onChanged(snapped);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pace = mode == TravelMode.run ? runPaceSPerKm : walkPaceSPerKm;
    final est = (valueKm * pace).round();

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        TweenAnimationBuilder<double>(
          tween: Tween(end: valueKm),
          duration: const Duration(milliseconds: 450),
          curve: Curves.easeOutCubic,
          builder: (_, v, __) =>
              Text(v.toStringAsFixed(1), style: AppText.display(68)),
        ),
        Padding(
          padding: const EdgeInsets.only(left: 6, bottom: 8),
          child: Text('km',
              style: AppText.display(22,
                  color: AppColors.textSecondary, weight: FontWeight.w500)),
        ),
        const Spacer(),
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('EST. TIME', style: AppText.label()),
            const SizedBox(height: 6),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              transitionBuilder: (c, a) => FadeTransition(
                opacity: a,
                child: SlideTransition(
                    position:
                        Tween(begin: const Offset(0, 0.5), end: Offset.zero)
                            .animate(a),
                    child: c),
              ),
              child: Text(formatDuration(est),
                  key: ValueKey(est),
                  style: AppText.display(22, color: AppColors.lime)),
            ),
          ]),
        ),
      ]),
      const SizedBox(height: 6),
      Slider(
          min: minKm,
          max: maxKm,
          value: valueKm.clamp(minKm, maxKm).toDouble(),
          onChanged: _set),
      Row(children: [
        for (final km in presets)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: _PresetPill(
                  km: km, selected: valueKm == km, onTap: () => _set(km)),
            ),
          ),
      ]),
    ]);
  }
}

class _PresetPill extends StatelessWidget {
  const _PresetPill(
      {required this.km, required this.selected, required this.onTap});

  final double km;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        height: 38,
        decoration: BoxDecoration(
          color: selected ? AppColors.lime : AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(19),
          border:
              Border.all(color: selected ? AppColors.lime : AppColors.border),
        ),
        alignment: Alignment.center,
        child: Text('${km.toStringAsFixed(0)}K',
            style: AppText.display(14,
                color: selected ? Colors.black : AppColors.textPrimary,
                weight: FontWeight.w600)),
      ),
    );
  }
}
