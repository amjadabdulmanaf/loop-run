import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../core/theme.dart';
import '../loop_models.dart';
import 'route_option_card.dart';

/// Swipeable loop cards; swiping changes the highlighted route on the map.
class RouteCarousel extends StatefulWidget {
  const RouteCarousel(
      {super.key,
      required this.options,
      required this.selected,
      required this.onSelected});

  final List<LoopOption> options;
  final int selected;
  final ValueChanged<int> onSelected;

  @override
  State<RouteCarousel> createState() => _RouteCarouselState();
}

class _RouteCarouselState extends State<RouteCarousel> {
  late final PageController _ctrl =
      PageController(viewportFraction: 0.82, initialPage: widget.selected);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PageView.builder(
      controller: _ctrl,
      padEnds: false,
      itemCount: widget.options.length,
      onPageChanged: (i) {
        HapticFeedback.selectionClick();
        widget.onSelected(i);
      },
      itemBuilder: (_, i) => GestureDetector(
        onTap: () => _ctrl.animateToPage(i,
            duration: const Duration(milliseconds: 380),
            curve: Curves.easeOutCubic),
        child: Padding(
          padding: const EdgeInsets.only(right: 10),
          child: RouteOptionCard(
            option: widget.options[i],
            color: AppColors.routeColors[i % AppColors.routeColors.length],
            index: i,
            selected: i == widget.selected,
          ),
        ),
      ).animate().fadeIn(delay: (90 * i).ms, duration: 420.ms).slideX(
          begin: 0.35,
          end: 0,
          delay: (90 * i).ms,
          duration: 520.ms,
          curve: Curves.easeOutCubic),
    );
  }
}
