import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../core/downloads.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/map_tiles.dart';
import '../../core/widgets/animated_loop_logo.dart';
import '../../core/widgets/confirm_delete.dart';
import '../../core/widgets/glass_icon_button.dart';
import '../../core/widgets/gradient_action_button.dart';
import '../../data/run_database.dart';
import '../share_card/share_card_screen.dart';
import '../strava/strava_widgets.dart';
import 'activity_gpx.dart';

class RunSummaryScreen extends StatefulWidget {
  const RunSummaryScreen(
      {super.key, required this.activityId, this.celebrate = false});

  final int activityId;
  final bool celebrate;

  @override
  State<RunSummaryScreen> createState() => _RunSummaryScreenState();
}

class _RunSummaryScreenState extends State<RunSummaryScreen>
    with SingleTickerProviderStateMixin {
  late final Future<ActivityDetail?> _detail =
      RunDatabase.instance.getActivity(widget.activityId);
  late final AnimationController _reveal = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1800));

  @override
  void dispose() {
    _reveal.dispose();
    super.dispose();
  }

  void _done() => Navigator.of(context).popUntil((r) => r.isFirst);

  Future<void> _delete() async {
    if (!await confirmDeleteActivity(context)) return;
    await RunDatabase.instance.deleteActivity(widget.activityId);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Activity deleted')));
    if (widget.celebrate) {
      _done();
    } else {
      Navigator.of(context).pop(true); // history refreshes its list
    }
  }

  bool _sharing = false;

  Future<void> _shareGpx(ActivityDetail d) async {
    if (_sharing) return;
    setState(() => _sharing = true);
    try {
      final a = d.activity;
      await Downloads.share(
        activityFileName(a),
        activityGpx(d),
        subject:
            'LoopRun · ${activityTitle(a)} · ${formatDateTime(a.startedAt)}',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Could not export: $e')));
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: FutureBuilder<ActivityDetail?>(
        future: _detail,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(
                child: AnimatedLoopLogo(size: 64, repeat: true));
          }
          final d = snap.data;
          if (d == null) {
            return Center(
                child: Text('Activity not found', style: AppText.body()));
          }
          if (!_reveal.isAnimating && !_reveal.isCompleted) {
            Future.delayed(const Duration(milliseconds: 400), () {
              if (mounted) _reveal.forward();
            });
          }
          return _content(d);
        },
      ),
    );
  }

  Widget _content(ActivityDetail d) {
    final a = d.activity;
    final bottom = MediaQuery.of(context).padding.bottom;
    final showStrava = d.points.length >= 2;
    final hasBar = widget.celebrate || showStrava;
    final stack = Stack(children: [
      CustomScrollView(slivers: [
        SliverToBoxAdapter(child: _mapHeader(d)),
        SliverPadding(
          // Strava + Done live in a fixed bar below (always visible, never over the content).
          padding: EdgeInsets.fromLTRB(20, 4, 20, hasBar ? 24 : 24 + bottom),
          sliver: SliverList.list(children: [
            if (widget.celebrate)
              Row(children: [
                const AnimatedLoopLogo(size: 44),
                const SizedBox(width: 12),
                Text(a.mode == 'walk' ? 'Walk complete' : 'Run complete',
                        style: AppText.display(28))
                    .animate()
                    .fadeIn(delay: 300.ms)
                    .slideX(begin: 0.2, end: 0, curve: Curves.easeOutCubic),
              ])
            else
              Text(a.mode == 'walk' ? 'Walk' : 'Run',
                  style: AppText.display(28)),
            const SizedBox(height: 6),
            Text(formatDateTime(a.startedAt),
                style: AppText.body(color: AppColors.textSecondary)),
            if (a.interrupted)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                    'Recording was interrupted — showing what was saved.',
                    style: AppText.body(color: AppColors.coral, size: 13)),
              ),
            const SizedBox(height: 20),
            _statsGrid(d),
            const SizedBox(height: 26),
            if (d.splits.isNotEmpty) ...[
              Text('SPLITS', style: AppText.label()),
              const SizedBox(height: 12),
              _splits(d.splits),
            ],
          ]),
        ),
      ]),
      Positioned(
        top: MediaQuery.of(context).padding.top + 8,
        right: 16,
        child: Row(children: [
          if (d.points.length >= 2) ...[
            GlassIconButton(
              tooltip: 'Export GPX',
              onTap: () => _shareGpx(d),
              child: _sharing
                  ? const AnimatedLoopLogo(size: 22, repeat: true)
                  : const Icon(Icons.ios_share_rounded,
                      size: 20, color: AppColors.textPrimary),
            ),
            const SizedBox(width: 10),
          ],
          GlassIconButton(
            tooltip: 'Delete activity',
            onTap: _delete,
            child: const Icon(Icons.delete_outline_rounded,
                size: 20, color: AppColors.coral),
          ),
        ])
            .animate()
            .fadeIn(delay: 600.ms)
            .scaleXY(begin: 0.6, end: 1, curve: Curves.easeOutBack),
      ),
      Positioned(
        top: MediaQuery.of(context).padding.top + 8,
        left: 16,
        child: GlassIconButton(
          icon:
              widget.celebrate ? Icons.close_rounded : Icons.arrow_back_rounded,
          onTap: widget.celebrate ? _done : () => Navigator.of(context).pop(),
        ),
      ),
    ]);
    if (!hasBar) return stack;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(child: stack),
      Container(
        padding: EdgeInsets.fromLTRB(20, 12, 20, 16 + bottom),
        decoration: const BoxDecoration(
          color: AppColors.bg,
          border: Border(top: BorderSide(color: AppColors.border)),
        ),
        // One compact row: Strava takes the width, Done is a round ✓ button.
        child: Row(children: [
          if (showStrava)
            Expanded(
              child: StravaUploadCard(detail: d, compact: widget.celebrate)
                  .animate()
                  .fadeIn(delay: 700.ms, duration: 400.ms)
                  .slideY(begin: 0.3, end: 0, curve: Curves.easeOutCubic),
            ),
          if (showStrava && widget.celebrate) const SizedBox(width: 12),
          if (widget.celebrate && showStrava)
            _DoneCircleButton(onPressed: _done)
                .animate()
                .fadeIn(delay: 900.ms)
                .scaleXY(begin: 0.6, end: 1, curve: Curves.easeOutBack),
          if (widget.celebrate && !showStrava)
            Expanded(
              child: GradientActionButton(
                      label: 'Done',
                      icon: Icons.check_rounded,
                      onPressed: _done)
                  .animate()
                  .fadeIn(delay: 900.ms)
                  .slideY(begin: 1, end: 0, curve: Curves.easeOutCubic),
            ),
        ]),
      ),
    ]);
  }

  Widget _mapHeader(ActivityDetail d) {
    final route = d.activity.route.map((p) => LatLng(p[0], p[1])).toList();
    final segments = <List<LatLng>>[];
    int? seg;
    for (final p in d.points) {
      if (p.segment != seg) {
        segments.add([]);
        seg = p.segment;
      }
      segments.last.add(LatLng(p.lat, p.lon));
    }
    final all = [...route, for (final s in segments) ...s];
    final height = MediaQuery.of(context).size.height * 0.42;
    if (all.length < 2) {
      return SizedBox(
        height: height,
        child: const Center(
            child: Icon(Icons.map_outlined,
                size: 48, color: AppColors.textSecondary)),
      );
    }
    final totalPts = segments.fold<int>(0, (n, s) => n + s.length);

    return SizedBox(
      height: height,
      child: Stack(children: [
        FlutterMap(
          options: MapOptions(
            initialCameraFit: CameraFit.bounds(
              bounds: LatLngBounds.fromPoints(all),
              padding: const EdgeInsets.fromLTRB(40, 90, 40, 40),
            ),
            backgroundColor: AppColors.bg,
            backgroundGridOptions:
                null, // plain dark background instead of a grid while tiles load
            interactionOptions:
                const InteractionOptions(flags: InteractiveFlag.none),
          ),
          children: [
            const AppTileLayer(),
            if (route.length >= 2)
              PolylineLayer(polylines: [
                Polyline(
                    points: route,
                    strokeWidth: 4,
                    color: AppColors.textSecondary.withValues(alpha: 0.35)),
              ]),
            AnimatedBuilder(
              animation: _reveal,
              builder: (_, __) {
                // draw the recorded track progressively, segment by segment
                var budget =
                    (totalPts * Curves.easeInOutCubic.transform(_reveal.value))
                        .ceil();
                final lines = <Polyline>[];
                for (final s in segments) {
                  if (budget <= 1) break;
                  final take = budget.clamp(0, s.length).toInt();
                  budget -= take;
                  if (take < 2) continue;
                  final pts = s.sublist(0, take);
                  lines
                    ..add(Polyline(
                        points: pts,
                        strokeWidth: 14,
                        color: AppColors.lime.withValues(alpha: 0.18)))
                    ..add(Polyline(
                        points: pts, strokeWidth: 4, color: AppColors.lime));
                }
                return PolylineLayer(polylines: lines);
              },
            ),
          ],
        ),
        const Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [AppColors.bg, Color(0x000A0C10)],
                ),
              ),
              child: SizedBox(height: 80),
            ),
          ),
        ),
        if (d.points.length >= 2)
          Positioned(
            right: 16,
            bottom: 10,
            child: _FlexLoopButton(onTap: () => openShareCard(context, d))
                .animate()
                .fadeIn(delay: 900.ms, duration: 400.ms)
                .slideX(
                    begin: 0.4,
                    end: 0,
                    delay: 900.ms,
                    curve: Curves.easeOutBack)
                .then(delay: 250.ms)
                .shimmer(
                    duration: 1300.ms,
                    color: Colors.white.withValues(alpha: 0.7)),
          ),
      ]),
    );
  }

  Widget _statsGrid(ActivityDetail d) {
    final a = d.activity;
    final climb = elevationGainM(d.points);
    final tiles = <Widget>[
      _StatTile(
          label: 'DISTANCE',
          value: a.distanceM / 1000,
          decimals: 2,
          unit: 'km',
          highlight: true),
      _StatTile(
          label: 'MOVING TIME',
          text: formatClock(Duration(seconds: a.movingS))),
      _StatTile(
          label: 'AVG PACE', text: formatPace(a.avgPaceSPerKm), unit: '/km'),
      if (a.routeDistanceM != null)
        _StatTile(
            label: 'LOOP DONE', value: a.progress * 100, decimals: 0, unit: '%')
      else
        _StatTile(label: 'CLIMB', value: climb, decimals: 0, unit: 'm'),
    ];
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      childAspectRatio: 1.7,
      children: [
        for (var i = 0; i < tiles.length; i++)
          tiles[i]
              .animate()
              .fadeIn(delay: (120 * i + 200).ms, duration: 400.ms)
              .slideY(
                  begin: 0.3,
                  end: 0,
                  delay: (120 * i + 200).ms,
                  curve: Curves.easeOutCubic),
      ],
    );
  }

  Widget _splits(List<StoredSplit> splits) {
    final fastest =
        splits.map((s) => s.durationS).reduce((a, b) => a < b ? a : b);
    final slowest =
        splits.map((s) => s.durationS).reduce((a, b) => a > b ? a : b);
    return Column(children: [
      for (var i = 0; i < splits.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(children: [
            SizedBox(
                width: 44,
                child: Text('KM ${splits[i].km}', style: AppText.label())),
            Expanded(
              child: LayoutBuilder(builder: (_, c) {
                // faster split = longer bar
                final range = (slowest - fastest).toDouble();
                final f = range == 0
                    ? 1.0
                    : 1 - (splits[i].durationS - fastest) / range * 0.6;
                final isFastest = splits[i].durationS == fastest;
                return Align(
                  alignment: Alignment.centerLeft,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: f),
                    duration: Duration(milliseconds: 700 + i * 120),
                    curve: Curves.easeOutCubic,
                    builder: (_, v, __) => Container(
                      width: c.maxWidth * v,
                      height: 26,
                      decoration: BoxDecoration(
                        gradient: isFastest ? AppColors.accentGradient : null,
                        color: isFastest ? null : AppColors.surfaceHigh,
                        borderRadius: BorderRadius.circular(13),
                      ),
                    ),
                  ),
                );
              }),
            ),
            const SizedBox(width: 12),
            SizedBox(
              width: 60,
              child: Text(formatPace(splits[i].durationS.toDouble()),
                  textAlign: TextAlign.right,
                  style: AppText.display(16,
                      color: splits[i].durationS == fastest
                          ? AppColors.lime
                          : AppColors.textPrimary)),
            ),
          ]),
        ),
    ]);
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile(
      {required this.label,
      this.value,
      this.decimals = 0,
      this.text,
      this.unit,
      this.highlight = false});

  final String label;
  final double? value;
  final int decimals;
  final String? text;
  final String? unit;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final color = highlight ? AppColors.lime : AppColors.textPrimary;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
            color: highlight
                ? AppColors.lime.withValues(alpha: 0.5)
                : AppColors.border),
      ),
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: AppText.label()),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: value != null
                      ? TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0, end: value!),
                          duration: const Duration(milliseconds: 1200),
                          curve: Curves.easeOutCubic,
                          builder: (_, v, __) => Text(
                              v.toStringAsFixed(decimals),
                              style: AppText.display(32, color: color)),
                        )
                      : Text(text ?? '',
                          style: AppText.display(32, color: color)),
                ),
              ),
              if (unit != null)
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 3),
                  child: Text(unit!,
                      style:
                          AppText.display(14, color: AppColors.textSecondary)),
                ),
            ]),
          ]),
    );
  }
}

/// Round lime "Done" button used next to the Strava button.
class _DoneCircleButton extends StatelessWidget {
  const _DoneCircleButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Done',
      child: Semantics(
        button: true,
        label: 'Done',
        child: GestureDetector(
          onTap: () {
            HapticFeedback.lightImpact();
            onPressed();
          },
          child: Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              gradient: AppColors.accentGradient,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                    color: AppColors.lime.withValues(alpha: 0.35),
                    blurRadius: 18,
                    offset: const Offset(0, 6))
              ],
            ),
            child:
                const Icon(Icons.check_rounded, color: Colors.black, size: 26),
          ),
        ),
      ),
    );
  }
}

/// "Flex this loop ↗": gradient pill on the route map that opens the share poster.
class _FlexLoopButton extends StatefulWidget {
  const _FlexLoopButton({required this.onTap});

  final VoidCallback onTap;

  @override
  State<_FlexLoopButton> createState() => _FlexLoopButtonState();
}

class _FlexLoopButtonState extends State<_FlexLoopButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Share image of this loop',
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: () {
          HapticFeedback.lightImpact();
          widget.onTap();
        },
        child: AnimatedScale(
          scale: _pressed ? 0.93 : 1,
          duration: const Duration(milliseconds: 120),
          child: Container(
            height: 40,
            padding: const EdgeInsets.fromLTRB(12, 0, 14, 0),
            decoration: BoxDecoration(
              gradient: AppColors.accentGradient,
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                    color: AppColors.lime.withValues(alpha: 0.35),
                    blurRadius: 18,
                    offset: const Offset(0, 6)),
              ],
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const SizedBox(
                  width: 24,
                  height: 16,
                  child: CustomPaint(painter: _MiniLoopMark())),
              const SizedBox(width: 8),
              Text('Flex this loop',
                  style: AppText.display(15,
                      color: Colors.black, weight: FontWeight.w600)),
              const SizedBox(width: 6),
              const Icon(Icons.north_east_rounded,
                  size: 17, color: Colors.black),
            ]),
          ),
        ),
      ),
    );
  }
}

/// The LoopRun track mark in black (running track + white runner dot), sized for a pill.
class _MiniLoopMark extends CustomPainter {
  const _MiniLoopMark();

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 3.0;
    final r = size.height / 2 - stroke / 2;
    final track = RRect.fromRectAndRadius(
      Rect.fromLTWH(
          stroke / 2, stroke / 2, size.width - stroke, size.height - stroke),
      Radius.circular(r),
    );
    canvas.drawRRect(
        track,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..color = Colors.black);
    // runner dot on the top-right bend
    final dot = Offset(size.width - r * 0.75, r * 0.45 + stroke / 2);
    canvas.drawCircle(dot, 3.6, Paint()..color = Colors.black);
    canvas.drawCircle(dot, 2.3, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant _MiniLoopMark oldDelegate) => false;
}
