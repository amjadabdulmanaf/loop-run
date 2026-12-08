import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../core/format.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/animated_loop_logo.dart';
import '../../../data/run_database.dart';
import '../loop_models.dart';

Future<SavedRoute?> showSavedLoops(BuildContext context) {
  return showModalBottomSheet<SavedRoute>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (_) => const _SavedLoopsSheet(),
  );
}

class _SavedLoopsSheet extends StatefulWidget {
  const _SavedLoopsSheet();

  @override
  State<_SavedLoopsSheet> createState() => _SavedLoopsSheetState();
}

class _SavedLoopsSheetState extends State<_SavedLoopsSheet> {
  List<SavedRoute>? _items;

  @override
  void initState() {
    super.initState();
    RunDatabase.instance.listSavedRoutes().then((v) {
      if (mounted) setState(() => _items = v);
    });
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                      color: AppColors.border,
                      borderRadius: BorderRadius.circular(2)),
                ),
              ),
              const SizedBox(height: 18),
              Text('Saved loops', style: AppText.display(24)),
              const SizedBox(height: 12),
              if (items == null)
                const Padding(
                    padding: EdgeInsets.all(32),
                    child:
                        Center(child: AnimatedLoopLogo(size: 48, repeat: true)))
              else if (items.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 32),
                  child: Column(children: [
                    const Icon(Icons.favorite_border_rounded,
                        color: AppColors.textSecondary, size: 40),
                    const SizedBox(height: 12),
                    Text('Tap the heart on a loop to save it here.',
                        textAlign: TextAlign.center,
                        style: AppText.body(color: AppColors.textSecondary)),
                  ]),
                )
              else
                ConstrainedBox(
                  constraints: BoxConstraints(
                      maxHeight: MediaQuery.of(context).size.height * 0.55),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: items.length,
                    itemBuilder: (_, i) {
                      final r = items[i];
                      return Dismissible(
                        key: ValueKey(r.id),
                        direction: DismissDirection.endToStart,
                        onDismissed: (_) {
                          HapticFeedback.mediumImpact();
                          RunDatabase.instance.deleteSavedRoute(r.id);
                          setState(() => items.remove(r));
                        },
                        background: Container(
                          alignment: Alignment.centerRight,
                          padding: const EdgeInsets.only(right: 20),
                          child: const Icon(Icons.delete_outline_rounded,
                              color: AppColors.coral),
                        ),
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 4, vertical: 2),
                          leading: Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: AppColors.lime.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Icon(
                              r.mode == TravelMode.walk
                                  ? Icons.directions_walk_rounded
                                  : Icons.directions_run_rounded,
                              color: AppColors.lime,
                            ),
                          ),
                          title: Text(r.name, style: AppText.display(17)),
                          subtitle: Text(
                            '${formatDistance(r.option.distanceM)} · ↑${r.option.ascentM.round()} m · saved ${r.createdAt.day} ${formatMonth(r.createdAt)}',
                            style: AppText.body(
                                color: AppColors.textSecondary, size: 12),
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded,
                              color: AppColors.textSecondary),
                          onTap: () => Navigator.pop(context, r),
                        ),
                      )
                          .animate()
                          .fadeIn(delay: (50 * i).ms, duration: 300.ms)
                          .slideX(
                              begin: 0.15,
                              end: 0,
                              delay: (50 * i).ms,
                              curve: Curves.easeOutCubic);
                    },
                  ),
                ),
            ]),
      ),
    );
  }
}
