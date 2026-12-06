import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../core/theme.dart';
import '../../core/widgets/animated_loop_logo.dart';
import '../route_planner/route_planner_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  void _go() {
    Future.delayed(const Duration(milliseconds: 450), () {
      if (!mounted) return;
      Navigator.of(context).pushReplacement(PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 700),
        pageBuilder: (_, __, ___) => const RoutePlannerScreen(),
        transitionsBuilder: (_, a, __, child) {
          final curved = CurvedAnimation(parent: a, curve: Curves.easeOutCubic);
          return FadeTransition(
            opacity: curved,
            child: ScaleTransition(scale: Tween(begin: 1.06, end: 1.0).animate(curved), child: child),
          );
        },
      ));
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          AnimatedLoopLogo(size: 128, onDrawn: _go),
          const SizedBox(height: 28),
          Text('LoopRun', style: AppText.display(40))
              .animate()
              .fadeIn(delay: 450.ms, duration: 500.ms)
              .slideY(begin: 0.5, end: 0, delay: 450.ms, duration: 600.ms, curve: Curves.easeOutCubic),
          const SizedBox(height: 10),
          Text('Run in circles. On purpose.', style: AppText.body(color: AppColors.textSecondary))
              .animate()
              .fadeIn(delay: 800.ms, duration: 500.ms),
        ]),
      ),
    );
  }
}
