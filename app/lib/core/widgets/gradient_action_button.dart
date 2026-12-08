import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../theme.dart';
import 'animated_loop_logo.dart';

/// Big neon pill button with press-scale, glow and a shimmering loading state.
class GradientActionButton extends StatefulWidget {
  const GradientActionButton({
    super.key,
    required this.label,
    required this.icon,
    this.onPressed,
    this.loading = false,
    this.loadingLabel = 'Loading…',
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool loading;
  final String loadingLabel;

  @override
  State<GradientActionButton> createState() => _GradientActionButtonState();
}

class _GradientActionButtonState extends State<GradientActionButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final textStyle =
        AppText.display(17, color: Colors.black, weight: FontWeight.w700);
    Widget body = AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      height: 58,
      decoration: BoxDecoration(
        gradient: AppColors.accentGradient,
        borderRadius: BorderRadius.circular(29),
        boxShadow: [
          BoxShadow(
            color:
                AppColors.lime.withValues(alpha: widget.loading ? 0.12 : 0.35),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Center(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          transitionBuilder: (child, a) => FadeTransition(
            opacity: a,
            child: SlideTransition(
              position: Tween(begin: const Offset(0, 0.4), end: Offset.zero)
                  .animate(a),
              child: child,
            ),
          ),
          child: widget.loading
              ? Row(
                  key: const ValueKey('loading'),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                      const AnimatedLoopLogo(
                          size: 30, repeat: true, color: Colors.black),
                      const SizedBox(width: 12),
                      Text(widget.loadingLabel, style: textStyle),
                    ])
              : Row(
                  key: ValueKey(widget.label),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                      Icon(widget.icon, color: Colors.black),
                      const SizedBox(width: 8),
                      Text(widget.label, style: textStyle),
                    ]),
        ),
      ),
    );

    if (widget.loading) {
      body = body.animate(onPlay: (c) => c.repeat()).shimmer(
          duration: 1400.ms, color: Colors.white.withValues(alpha: 0.55));
    }

    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      onTap: widget.loading || widget.onPressed == null
          ? null
          : () {
              HapticFeedback.mediumImpact();
              widget.onPressed!();
            },
      child: AnimatedScale(
        scale: _pressed ? 0.96 : 1,
        duration: const Duration(milliseconds: 120),
        child: body,
      ),
    );
  }
}
