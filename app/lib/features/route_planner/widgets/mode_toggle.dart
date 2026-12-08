import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme.dart';
import '../loop_models.dart';

/// Run / Walk segmented control with a sliding neon pill.
class ModeToggle extends StatelessWidget {
  const ModeToggle({super.key, required this.value, required this.onChanged});

  final TravelMode value;
  final ValueChanged<TravelMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final isRun = value == TravelMode.run;
    return Container(
      height: 52,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: AppColors.border),
      ),
      child: Stack(fit: StackFit.expand, children: [
        AnimatedAlign(
          alignment: isRun ? Alignment.centerLeft : Alignment.centerRight,
          duration: const Duration(milliseconds: 420),
          curve: Curves.easeOutBack,
          child: FractionallySizedBox(
            widthFactor: 0.5,
            heightFactor: 1,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: AppColors.accentGradient,
                borderRadius: BorderRadius.circular(22),
                boxShadow: [
                  BoxShadow(
                      color: AppColors.lime.withValues(alpha: 0.3),
                      blurRadius: 16)
                ],
              ),
            ),
          ),
        ),
        Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _segment(TravelMode.run, Icons.directions_run_rounded, 'Run'),
          _segment(TravelMode.walk, Icons.directions_walk_rounded, 'Walk'),
        ]),
      ]),
    );
  }

  Widget _segment(TravelMode mode, IconData icon, String label) {
    final selected = mode == value;
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (selected) return;
          HapticFeedback.selectionClick();
          onChanged(mode);
        },
        child: TweenAnimationBuilder<Color?>(
          tween: ColorTween(
              end: selected ? Colors.black : AppColors.textSecondary),
          duration: const Duration(milliseconds: 250),
          builder: (_, c, __) =>
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            AnimatedScale(
              scale: selected ? 1.15 : 1,
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOutBack,
              child: Icon(icon, color: c, size: 20),
            ),
            const SizedBox(width: 6),
            Text(label,
                style: AppText.display(15,
                    color: c ?? AppColors.textSecondary,
                    weight: FontWeight.w600)),
          ]),
        ),
      ),
    );
  }
}
