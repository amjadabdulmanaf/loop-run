import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config.dart';
import '../../core/format.dart';
import '../../core/settings.dart';
import '../../core/tile_cache.dart';
import '../../core/tile_sources.dart';
import '../../core/theme.dart';
import '../../core/widgets/animated_loop_logo.dart';
import '../../core/widgets/confirm_delete.dart';
import '../../core/widgets/glass_icon_button.dart';
import '../../data/run_database.dart';
import '../run_tracker/run_summary_screen.dart';
import '../strava/strava_widgets.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  List<ActivityRecord>? _items;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final items = await RunDatabase.instance.listActivities();
    if (mounted) setState(() => _items = items);
  }

  Future<void> _open(ActivityRecord a) async {
    await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => RunSummaryScreen(activityId: a.id)));
    _load();
  }

  void _openSettings() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      constraints:
          BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (_) => const _SettingsSheet(),
    );
  }

  Future<bool> _confirmDelete() => confirmDeleteActivity(context);

  Future<void> _delete(ActivityRecord a) async {
    if (!await _confirmDelete()) return;
    await RunDatabase.instance.deleteActivity(a.id);
    if (!mounted) return;
    setState(() => _items?.remove(a));
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Activity deleted')));
  }

  /// Long-press menu on an activity.
  void _showActions(ActivityRecord a) {
    HapticFeedback.mediumImpact();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(2)),
            ),
            const SizedBox(height: 12),
            ListTile(
              leading: const Icon(Icons.open_in_new_rounded,
                  color: AppColors.textPrimary),
              title: Text('Open', style: AppText.body(size: 16)),
              onTap: () {
                Navigator.pop(ctx);
                _open(a);
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline_rounded,
                  color: AppColors.coral),
              title: Text('Delete activity',
                  style: AppText.body(size: 16, color: AppColors.coral)),
              onTap: () {
                Navigator.pop(ctx);
                _delete(a);
              },
            ),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: CustomScrollView(slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Row(children: [
                GlassIconButton(
                    icon: Icons.arrow_back_rounded,
                    onTap: () => Navigator.of(context).pop()),
                const SizedBox(width: 14),
                Expanded(
                    child: Text('Your activities', style: AppText.display(26))),
                GlassIconButton(
                    icon: Icons.tune_rounded,
                    tooltip: 'Settings',
                    onTap: _openSettings),
              ]),
            ).animate().fadeIn(duration: 350.ms).slideX(begin: -0.1, end: 0),
          ),
          if (items == null)
            const SliverFillRemaining(
                child: Center(child: AnimatedLoopLogo(size: 64, repeat: true)))
          else if (items.isEmpty)
            SliverFillRemaining(child: _empty())
          else ...[
            SliverToBoxAdapter(child: _weekCard(items)),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
                child: Row(children: [
                  const Icon(Icons.swipe_left_rounded,
                      size: 14, color: AppColors.textSecondary),
                  const SizedBox(width: 6),
                  Text('Swipe left or long-press an activity to delete it',
                      style: AppText.body(
                          color: AppColors.textSecondary, size: 12)),
                ]),
              ),
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                  16, 8, 16, 24 + MediaQuery.of(context).padding.bottom),
              sliver: SliverList.builder(
                itemCount: items.length,
                itemBuilder: (_, i) {
                  final a = items[i];
                  return Dismissible(
                    key: ValueKey(a.id),
                    direction: DismissDirection.endToStart,
                    confirmDismiss: (_) => _confirmDelete(),
                    onDismissed: (_) async {
                      await RunDatabase.instance.deleteActivity(a.id);
                      if (mounted) setState(() => items.remove(a));
                    },
                    background: Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.only(right: 24),
                      alignment: Alignment.centerRight,
                      decoration: BoxDecoration(
                        color: AppColors.coral.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: const Icon(Icons.delete_outline_rounded,
                          color: AppColors.coral),
                    ),
                    child: _ActivityTile(
                        activity: a,
                        onTap: () => _open(a),
                        onLongPress: () => _showActions(a)),
                  )
                      .animate()
                      .fadeIn(delay: (60 * i.clamp(0, 10)).ms, duration: 350.ms)
                      .slideY(
                          begin: 0.25,
                          end: 0,
                          delay: (60 * i.clamp(0, 10)).ms,
                          curve: Curves.easeOutCubic);
                },
              ),
            ),
          ],
        ]),
      ),
    );
  }

  Widget _empty() {
    return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      const AnimatedLoopLogo(
          size: 90, repeat: true, duration: Duration(milliseconds: 2400)),
      const SizedBox(height: 24),
      Text('No activities yet', style: AppText.display(22)),
      const SizedBox(height: 8),
      Text('Go make your first loop.',
          style: AppText.body(color: AppColors.textSecondary)),
    ]).animate().fadeIn(duration: 500.ms);
  }

  Widget _weekCard(List<ActivityRecord> items) {
    final now = DateTime.now();
    final weekStart = DateTime(now.year, now.month, now.day)
        .subtract(Duration(days: now.weekday - 1));
    final week = items.where((a) => !a.startedAt.isBefore(weekStart)).toList();
    final km = week.fold<double>(0, (s, a) => s + a.distanceM) / 1000;
    final secs = week.fold<int>(0, (s, a) => s + a.movingS);
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: AppColors.accentGradient,
        borderRadius: BorderRadius.circular(26),
        boxShadow: [
          BoxShadow(
              color: AppColors.lime.withValues(alpha: 0.25), blurRadius: 24)
        ],
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('THIS WEEK', style: AppText.label(color: Colors.black54)),
            const SizedBox(height: 8),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: km),
                duration: const Duration(milliseconds: 1200),
                curve: Curves.easeOutCubic,
                builder: (_, v, __) => Text(v.toStringAsFixed(1),
                    style: AppText.display(48, color: Colors.black)),
              ),
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 6),
                child: Text('km',
                    style: AppText.display(18, color: Colors.black54)),
              ),
            ]),
          ]),
        ),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text('${week.length} ${week.length == 1 ? 'activity' : 'activities'}',
              style: AppText.display(16, color: Colors.black)),
          const SizedBox(height: 4),
          Text(formatClock(Duration(seconds: secs)),
              style: AppText.display(16, color: Colors.black54)),
        ]),
      ]),
    )
        .animate()
        .fadeIn(duration: 400.ms)
        .scaleXY(begin: 0.95, end: 1, curve: Curves.easeOutBack);
  }
}

class _ActivityTile extends StatelessWidget {
  const _ActivityTile(
      {required this.activity, required this.onTap, this.onLongPress});
  final ActivityRecord activity;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final a = activity;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: onTap,
          onLongPress: onLongPress,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(children: [
              Container(
                width: 54,
                height: 58,
                decoration: BoxDecoration(
                    color: AppColors.surfaceHigh,
                    borderRadius: BorderRadius.circular(16)),
                child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text('${a.startedAt.day}', style: AppText.display(22)),
                      const SizedBox(height: 2),
                      Text(formatMonth(a.startedAt).toUpperCase(),
                          style: AppText.label()),
                    ]),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Icon(
                            a.mode == 'walk'
                                ? Icons.directions_walk_rounded
                                : Icons.directions_run_rounded,
                            size: 16,
                            color: AppColors.lime),
                        const SizedBox(width: 6),
                        Text(formatDistance(a.distanceM),
                            style: AppText.display(22)),
                        if (a.interrupted) ...[
                          const SizedBox(width: 8),
                          Text('INTERRUPTED',
                              style: AppText.label(color: AppColors.coral)),
                        ],
                        if (a.sentToStrava) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: stravaOrange.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text('STRAVA ✓',
                                style: AppText.label(color: stravaOrange)),
                          ),
                        ],
                      ]),
                      const SizedBox(height: 6),
                      Text(
                        '${formatClock(Duration(seconds: a.movingS))}  ·  ${formatPace(a.avgPaceSPerKm)} /km',
                        style: AppText.body(
                            color: AppColors.textSecondary, size: 13),
                      ),
                    ]),
              ),
              const Icon(Icons.chevron_right_rounded,
                  color: AppColors.textSecondary),
            ]),
          ),
        ),
      ),
    );
  }
}

class _SettingsSheet extends StatelessWidget {
  const _SettingsSheet();

  @override
  Widget build(BuildContext context) {
    final settings = AppSettings.instance;
    return SafeArea(
      child: ListenableBuilder(
        listenable: settings,
        builder: (_, __) => SingleChildScrollView(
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
                Text('Settings', style: AppText.display(24)),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  activeThumbColor: AppColors.lime,
                  title: Text('Voice coach', style: AppText.body(size: 16)),
                  subtitle: Text(
                      'Spoken km splits, halfway, off-route and finish',
                      style: AppText.body(
                          color: AppColors.textSecondary, size: 12)),
                  value: settings.voice,
                  onChanged: (v) {
                    HapticFeedback.selectionClick();
                    settings.setVoice(v);
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  activeThumbColor: AppColors.lime,
                  title: Text('Auto-pause', style: AppText.body(size: 16)),
                  subtitle: Text(
                      'Pause the clock when you stop (traffic lights, water breaks)',
                      style: AppText.body(
                          color: AppColors.textSecondary, size: 12)),
                  value: settings.autoPause,
                  onChanged: (v) {
                    HapticFeedback.selectionClick();
                    settings.setAutoPause(v);
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  activeThumbColor: AppColors.lime,
                  title: Text('Auto-finish at loop end',
                      style: AppText.body(size: 16)),
                  subtitle: Text(
                      'Back at the start of a planned loop: finish after a 10 s countdown',
                      style: AppText.body(
                          color: AppColors.textSecondary, size: 12)),
                  value: settings.autoFinish,
                  onChanged: (v) {
                    HapticFeedback.selectionClick();
                    settings.setAutoFinish(v);
                  },
                ),
                const Divider(height: 24),
                ListenableBuilder(
                  listenable: TileSources.instance,
                  builder: (_, __) {
                    final tiles = TileSources.instance;
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.layers_outlined,
                          color: tiles.usingFallback
                              ? AppColors.coral
                              : AppColors.textSecondary),
                      title: Text('Map source', style: AppText.body(size: 16)),
                      subtitle: Text(tiles.statusText,
                          style: AppText.body(
                              color: AppColors.textSecondary, size: 12)),
                      trailing: tiles.usingFallback && hasCartoKey
                          ? TextButton(
                              onPressed: () {
                                HapticFeedback.selectionClick();
                                tiles.retry();
                                TileCache.instance.probeSources();
                              },
                              child: Text('Retry',
                                  style: AppText.body(
                                      color: AppColors.lime, size: 14)),
                            )
                          : null,
                    );
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.privacy_tip_outlined,
                      color: AppColors.textSecondary),
                  title: Text('Privacy policy', style: AppText.body(size: 16)),
                  trailing: const Icon(Icons.open_in_new,
                      size: 18, color: AppColors.textSecondary),
                  onTap: () => launchUrl(Uri.parse(privacyPolicyUrl),
                      mode: LaunchMode.externalApplication),
                ),
              ]),
        ),
      ),
    );
  }
}
