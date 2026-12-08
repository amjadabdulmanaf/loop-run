import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme.dart';
import '../../core/widgets/brand_mark.dart';
import '../route_planner/route_planner_screen.dart';

/// Animated splash. The first frame is identical to the Android system splash
/// (same mark, same size, same position), so the hand-off is invisible. Then:
///  1. the runner laps the track as a comet and the glow pulses,
///  2. the mark lifts and the "LoopRun" letters run in one by one,
///  3. the tagline fades in,
///  4. everything zooms/fades into the map.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  /// Outer width of the mark: 144 dp, same as the native splash icon.
  static const double markWidth = 144;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1900));

  static const _word = 'LoopRun';

  @override
  void initState() {
    super.initState();
    _c.forward().whenComplete(_go);
    Future.delayed(
        const Duration(milliseconds: 950), HapticFeedback.lightImpact);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _go() {
    if (!mounted) return;
    Navigator.of(context).pushReplacement(PageRouteBuilder(
      transitionDuration: const Duration(milliseconds: 650),
      pageBuilder: (_, __, ___) => const RoutePlannerScreen(),
      transitionsBuilder: (_, a, __, child) {
        final curved = CurvedAnimation(parent: a, curve: Curves.easeOutCubic);
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
              scale: Tween(begin: 1.08, end: 1.0).animate(curved),
              child: child),
        );
      },
    ));
  }

  /// 0..1 progress of [t] inside [begin, end].
  double _seg(double t, double begin, double end,
          [Curve curve = Curves.easeOutCubic]) =>
      curve.transform(((t - begin) / (end - begin)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = _c.value;
          // 1. one comet lap: 0.00 -> 0.50
          final lap = _seg(t, 0.0, 0.5, Curves.easeInOutCubic);
          final head = 0.8 + lap;
          final length = 0.8 - 0.5 * math.sin(math.pi * lap);
          final glow = 1.0 + 0.8 * math.sin(math.pi * _seg(t, 0.35, 0.65));
          // 2. lift + wordmark: 0.40 -> 0.75
          final lift = _seg(t, 0.40, 0.65);
          // 3. tagline: 0.65 -> 0.85
          final tagline = _seg(t, 0.65, 0.85);
          // 4. exit: 0.88 -> 1.0
          final exit = _seg(t, 0.88, 1.0, Curves.easeInCubic);

          return Opacity(
            opacity: 1 - exit,
            child: Transform.scale(
              scale: 1 + 0.15 * exit,
              child: Center(
                child: Transform.translate(
                  offset: Offset(0, -46 * lift),
                  child: Stack(
                      clipBehavior: Clip.none,
                      alignment: Alignment.center,
                      children: [
                        SizedBox(
                          width: SplashScreen.markWidth,
                          height: SplashScreen.markWidth,
                          child: CustomPaint(
                              painter: BrandMarkPainter(
                                  head: head, length: length, glow: glow)),
                        ),
                        Positioned(
                          top: SplashScreen.markWidth * 0.5 + 64,
                          child: Column(children: [
                            Row(mainAxisSize: MainAxisSize.min, children: [
                              for (var i = 0; i < _word.length; i++)
                                Builder(builder: (_) {
                                  final p = _seg(t, 0.42 + i * 0.035,
                                      0.62 + i * 0.035, Curves.easeOutBack);
                                  return Opacity(
                                    opacity: p.clamp(0.0, 1.0),
                                    child: Transform.translate(
                                      offset: Offset(0, 22 * (1 - p)),
                                      child: Text(
                                        _word[i],
                                        style: AppText.display(42,
                                            color: i < 4
                                                ? AppColors.textPrimary
                                                : AppColors.lime),
                                      ),
                                    ),
                                  );
                                }),
                            ]),
                            const SizedBox(height: 10),
                            Opacity(
                              opacity: tagline,
                              child: Transform.translate(
                                offset: Offset(0, 8 * (1 - tagline)),
                                child: Text('Run in circles. On purpose.',
                                    style: AppText.body(
                                        color: AppColors.textSecondary)),
                              ),
                            ),
                          ]),
                        ),
                      ]),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
