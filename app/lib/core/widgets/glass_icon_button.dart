import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';

class GlassIconButton extends StatelessWidget {
  const GlassIconButton(
      {super.key,
      this.icon,
      this.child,
      this.onTap,
      this.size = 46,
      this.tooltip});

  final IconData? icon;
  final Widget? child;
  final VoidCallback? onTap;
  final double size;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final btn = Material(
      color: AppColors.surface.withValues(alpha: 0.88),
      shape: const CircleBorder(side: BorderSide(color: AppColors.border)),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap == null
            ? null
            : () {
                HapticFeedback.lightImpact();
                onTap!();
              },
        child: SizedBox(
          width: size,
          height: size,
          child: Center(
              child:
                  child ?? Icon(icon, size: 20, color: AppColors.textPrimary)),
        ),
      ),
    );
    return tooltip == null ? btn : Tooltip(message: tooltip!, child: btn);
  }
}
