import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme.dart';

/// 3 · 2 · 1 · GO overlay. Completes when the countdown is done.
Future<void> showCountdown(BuildContext context) {
  return Navigator.of(context).push(PageRouteBuilder<void>(
    opaque: false,
    transitionDuration: const Duration(milliseconds: 250),
    reverseTransitionDuration: const Duration(milliseconds: 300),
    pageBuilder: (_, __, ___) => const _Countdown(),
    transitionsBuilder: (_, a, __, child) =>
        FadeTransition(opacity: a, child: child),
  ));
}

class _Countdown extends StatefulWidget {
  const _Countdown();

  @override
  State<_Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<_Countdown> {
  static const _steps = ['3', '2', '1', 'GO'];
  int _i = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    HapticFeedback.heavyImpact();
    _timer = Timer.periodic(const Duration(milliseconds: 850), (t) {
      if (_i < _steps.length - 1) {
        setState(() => _i++);
        HapticFeedback.heavyImpact();
      } else {
        t.cancel();
        Future.delayed(const Duration(milliseconds: 350), () {
          if (mounted) Navigator.of(context).pop();
        });
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isGo = _i == _steps.length - 1;
    return Scaffold(
      backgroundColor: Colors.black.withValues(alpha: 0.86),
      body: Center(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 420),
          transitionBuilder: (child, a) => FadeTransition(
            opacity: a,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.3, end: 1).animate(
                  CurvedAnimation(parent: a, curve: Curves.easeOutBack)),
              child: child,
            ),
          ),
          child: Text(
            _steps[_i],
            key: ValueKey(_i),
            style: AppText.display(isGo ? 110 : 160,
                color: isGo ? AppColors.lime : Colors.white),
          ),
        ),
      ),
    );
  }
}
