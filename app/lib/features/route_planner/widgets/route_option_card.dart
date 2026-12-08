import 'package:flutter/material.dart';

import '../../../core/format.dart';
import '../../../core/theme.dart';
import '../loop_models.dart';

class RouteOptionCard extends StatelessWidget {
  const RouteOptionCard({
    super.key,
    required this.option,
    required this.color,
    required this.index,
    required this.selected,
  });

  final LoopOption option;
  final Color color;
  final int index;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      scale: selected ? 1 : 0.92,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 320),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        decoration: BoxDecoration(
          color: AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
              color: selected ? color : AppColors.border,
              width: selected ? 1.6 : 1),
          boxShadow: selected
              ? [
                  BoxShadow(
                      color: color.withValues(alpha: 0.25), blurRadius: 22)
                ]
              : const [],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
                width: 8,
                height: 8,
                decoration:
                    BoxDecoration(color: color, shape: BoxShape.circle)),
            const SizedBox(width: 8),
            Text('LOOP ${index + 1}', style: AppText.label(color: color)),
            const Spacer(),
            if (option.overlapRatio > 0.15)
              Text('OUT & BACK', style: AppText.label(color: AppColors.coral)),
          ]),
          const Spacer(),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: option.distanceM / 1000),
              duration: const Duration(milliseconds: 900),
              curve: Curves.easeOutCubic,
              builder: (_, v, __) =>
                  Text(v.toStringAsFixed(2), style: AppText.display(36)),
            ),
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 4),
              child: Text('km',
                  style: AppText.display(15, color: AppColors.textSecondary)),
            ),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            _stat(Icons.timer_outlined, formatDuration(option.estDurationS)),
            const SizedBox(width: 16),
            _stat(Icons.landscape_outlined, '${option.ascentM.round()} m'),
          ]),
        ]),
      ),
    );
  }

  Widget _stat(IconData icon, String text) =>
      Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 15, color: AppColors.textSecondary),
        const SizedBox(width: 4),
        Text(text,
            style: AppText.body(color: AppColors.textSecondary, size: 13)),
      ]);
}
