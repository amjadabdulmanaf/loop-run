import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart' hide Split;
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../core/format.dart';
import '../../core/map_animator.dart';
import '../../core/map_tiles.dart';
import '../../core/settings.dart';
import '../../core/theme.dart';
import '../../core/widgets/glass_icon_button.dart';
import '../../core/widgets/gradient_action_button.dart';
import '../../core/widgets/hold_to_confirm_button.dart';
import '../../core/widgets/pulsing_marker.dart';
import '../route_planner/loop_models.dart';
import '../share_card/loop_mark.dart';
import 'engine/geo.dart';
import 'engine/tracking_engine.dart';
import 'run_session.dart';
import 'run_summary_screen.dart';
import 'widgets/stats_panel.dart';

class RunTrackerScreen extends StatefulWidget {
  const RunTrackerScreen({
    super.key,
    required this.mode,
    this.route,
    this.targetM,
    this.routeColor = AppColors.lime,
  });

  final TravelMode mode;
  final List<LatLng>? route;
  final int? targetM;
  final Color routeColor;

  @override
  State<RunTrackerScreen> createState() => _RunTrackerScreenState();
}

class _RunTrackerScreenState extends State<RunTrackerScreen>
    with TickerProviderStateMixin {
  late final RunSession _session = RunSession(
      mode: widget.mode, route: widget.route, targetM: widget.targetM);
  final _map = MapController();
  late final _mover = MapAnimator(this, _map);
  StreamSubscription<RunEvent>? _eventsSub;

  bool _mapReady = false;

  /// Measured overlays, so "follow me" keeps the runner between them.
  final _statsKey = GlobalKey();
  final _controlsKey = GlobalKey();

  double _heightOf(GlobalKey k, double fallback) {
    final box = k.currentContext?.findRenderObject() as RenderBox?;
    return (box != null && box.hasSize) ? box.size.height : fallback;
  }

  double get _topInset =>
      MediaQuery.paddingOf(context).top + 8 + _heightOf(_statsKey, 260) + 10;
  double get _bottomInset => _heightOf(_controlsKey, 150);
  bool _follow = true;
  bool _finishing = false;
  String? _startError;
  Split? _lastSplit;
  Timer? _splitTimer;

  /// "Loop complete" card; [_countdown] is set while auto-finish counts down.
  bool _loopDone = false;
  int? _countdown;
  Timer? _finishTimer;
  LatLng? _lastCentered;

  // Map geometry cached between frames (the screen rebuilds every second).
  late final List<LatLng> _routeAll = [
    for (final p in _session.engine.matcher?.points ?? const <GeoPoint>[])
      LatLng(p.lat, p.lon)
  ];
  double _routeDoneM = -1;
  List<LatLng> _routeDone = const [];
  final List<List<LatLng>> _trail =
      []; // one list per segment (split at manual pauses)
  int _trailCount = 0; // track points already copied into _trail
  int? _trailSegment;

  @override
  void initState() {
    super.initState();
    _session.addListener(_onSnapshot);
    _eventsSub = _session.events.listen(_onEvent);
    _session.start().catchError((Object e) {
      if (mounted) setState(() => _startError = e.toString());
    });
  }

  @override
  void dispose() {
    _session.removeListener(_onSnapshot);
    _eventsSub?.cancel();
    _splitTimer?.cancel();
    _finishTimer?.cancel();
    _mover.dispose();
    _session.dispose();
    super.dispose();
  }

  void _onSnapshot() {
    final pos = _session.snapshot?.position;
    if (pos != null && _follow && _mapReady) {
      final p = LatLng(pos.lat, pos.lon);
      if (_lastCentered == null) {
        _mover.animateToVisible(p, 17,
            topInset: _topInset, bottomInset: _bottomInset);
      } else if (const Distance().distance(_lastCentered!, p) > 2) {
        _mover.animateTo(
          _mover.centerShowing(p, _map.camera.zoom,
              topInset: _topInset, bottomInset: _bottomInset),
          _map.camera.zoom,
          duration: const Duration(milliseconds: 800),
          curve: Curves.easeOut,
        );
      }
      _lastCentered = p;
    }
    if (mounted) setState(() {});
  }

  void _onEvent(RunEvent e) {
    if (!mounted) return;
    switch (e) {
      case SplitEvent(:final split):
        _splitTimer?.cancel();
        setState(() => _lastSplit = split);
        _splitTimer = Timer(const Duration(seconds: 4), () {
          if (mounted) setState(() => _lastSplit = null);
        });
      case LoopCompleteEvent():
        _onLoopComplete();
      case ErrorEvent(:final message):
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  /// Shows the "Loop complete" card and, if enabled, finishes after 10 s.
  /// A plain Timer (not an animation) so it also runs with the screen off.
  void _onLoopComplete() {
    final auto = AppSettings.instance.autoFinish;
    setState(() {
      _loopDone = true;
      _countdown = auto ? 10 : null;
    });
    if (!auto) return;
    _finishTimer?.cancel();
    _finishTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      final left = (_countdown ?? 0) - 1;
      setState(() => _countdown = left);
      if (left <= 0) {
        t.cancel();
        _saveAndShowSummary();
      }
    });
  }

  void _keepGoing() {
    _finishTimer?.cancel();
    setState(() {
      _loopDone = false;
      _countdown = null;
    });
  }

  void _finishLoopNow() {
    _finishTimer?.cancel();
    _saveAndShowSummary();
  }

  Future<void> _finish() async {
    if (_finishing) return;
    setState(() => _finishing = true);
    final s = _session.snapshot;
    if (s != null && s.distanceM < 50) {
      final discard = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppColors.surface,
          title: Text('Very short activity', style: AppText.display(22)),
          content: Text('Less than 50 m recorded. Save it anyway?',
              style: AppText.body()),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Discard')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Save')),
          ],
        ),
      );
      if (!mounted) return;
      if (discard == null) {
        setState(() => _finishing = false);
        return;
      }
      if (discard) {
        await _session.discard();
        if (mounted) Navigator.of(context).pop();
        return;
      }
    }
    await _saveAndShowSummary(alreadyFinishing: true);
  }

  /// Stops tracking, saves the activity and opens the celebration summary.
  Future<void> _saveAndShowSummary({bool alreadyFinishing = false}) async {
    if (_finishing && !alreadyFinishing) return;
    _finishing = true;
    final id = await _session.finish();
    if (!mounted) return;
    if (id == null) {
      Navigator.of(context).pop();
      return;
    }
    Navigator.of(context).pushReplacement(PageRouteBuilder(
      transitionDuration: const Duration(milliseconds: 600),
      pageBuilder: (_, __, ___) =>
          RunSummaryScreen(activityId: id, celebrate: true),
      transitionsBuilder: (_, a, __, child) => FadeTransition(
        opacity: a,
        child: SlideTransition(
          position: Tween(begin: const Offset(0, 0.06), end: Offset.zero)
              .animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
          child: child,
        ),
      ),
    ));
  }

  // ------------------------------------------------------------- map layers

  List<Polyline> _routeLines(RunSnapshot? s) {
    final m = _session.engine.matcher;
    if (m == null) return const [];
    final done = s?.routeDoneM ?? 0;
    if (done != _routeDoneM) {
      _routeDoneM = done;
      _routeDone = done > 1
          ? [for (final p in m.slice(0, done)) LatLng(p.lat, p.lon)]
          : const [];
    }
    final c = widget.routeColor;
    return [
      Polyline(
          points: _routeAll, strokeWidth: 5, color: c.withValues(alpha: 0.28)),
      if (_routeDone.isNotEmpty) ...[
        Polyline(
            points: _routeDone,
            strokeWidth: 16,
            color: c.withValues(alpha: 0.18)),
        Polyline(points: _routeDone, strokeWidth: 5, color: c),
      ],
    ];
  }

  /// Copies only the new track points since the last frame.
  List<Polyline> _trailLines() {
    final pts = _session.engine.points;
    for (var i = _trailCount; i < pts.length; i++) {
      final tp = pts[i];
      if (tp.segment != _trailSegment || _trail.isEmpty) {
        _trail.add(<LatLng>[]);
        _trailSegment = tp.segment;
      }
      _trail.last.add(LatLng(tp.fix.lat, tp.fix.lon));
    }
    final grew = pts.length != _trailCount;
    _trailCount = pts.length;
    if (grew && _trail.isNotEmpty) {
      _trail.last =
          List.of(_trail.last); // new identity so the layer redraws it
    }
    return [
      for (final seg in _trail)
        if (seg.length >= 2)
          Polyline(
              points: seg,
              strokeWidth: 3,
              color: Colors.white.withValues(alpha: 0.9)),
    ];
  }

  // ------------------------------------------------------------- UI

  @override
  Widget build(BuildContext context) {
    final s = _session.snapshot;
    final pos = s?.position;
    final status = s?.status ?? RunStatus.idle;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(const SnackBar(
                content: Text('Pause, then hold the finish button to end.')));
        }
      },
      child: Scaffold(
        body: Stack(children: [
          FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter:
                  widget.route?.first ?? const LatLng(20.5937, 78.9629),
              initialZoom: widget.route == null ? 4 : 16,
              backgroundColor: AppColors.bg,
              maxZoom: 20, // closer than street level adds nothing
              backgroundGridOptions:
                  null, // plain dark background instead of a grid while tiles load
              interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
              onMapReady: () => _mapReady = true,
              onPositionChanged: (_, hasGesture) {
                if (hasGesture && _follow) {
                  setState(() => _follow = false);
                }
              },
            ),
            children: [
              const AppTileLayer(),
              PolylineLayer(polylines: [..._routeLines(s), ..._trailLines()]),
              if (pos != null)
                MarkerLayer(markers: [
                  Marker(
                    point: LatLng(pos.lat, pos.lon),
                    width: 80,
                    height: 80,
                    child: PulsingMarker(
                      color: status == RunStatus.running
                          ? AppColors.lime
                          : AppColors.coral,
                      size: 80,
                    ),
                  ),
                ]),
            ],
          ),
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [AppColors.bg, Color(0x000A0C10)],
                  ),
                ),
                child: SizedBox(height: 260),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
              child: Column(children: [
                KeyedSubtree(
                  key: _statsKey,
                  child: s != null
                      ? StatsPanel(snapshot: s, accent: widget.routeColor)
                          .animate()
                          .fadeIn(duration: 400.ms)
                          .slideY(
                              begin: -0.3, end: 0, curve: Curves.easeOutCubic)
                      : _waitingCard(),
                ),
                const SizedBox(height: 10),
                _OffRouteBanner(
                    visible: s?.offRoute ?? false, meters: s?.offRouteM),
                _SplitToast(split: _lastSplit),
              ]),
            ),
          ),
          // voice coach on/off
          Positioned(
            right: 16,
            bottom: 230 + MediaQuery.of(context).padding.bottom,
            child: GlassIconButton(
              tooltip:
                  _session.voiceOn ? 'Mute voice coach' : 'Unmute voice coach',
              onTap: () => _session.setVoice(!_session.voiceOn),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                transitionBuilder: (c, a) =>
                    ScaleTransition(scale: a, child: c),
                child: Icon(
                  _session.voiceOn
                      ? Icons.record_voice_over_rounded
                      : Icons.voice_over_off_rounded,
                  key: ValueKey(_session.voiceOn),
                  size: 20,
                  color: _session.voiceOn
                      ? AppColors.lime
                      : AppColors.textSecondary,
                ),
              ),
            ),
          ),
          // recenter
          Positioned(
            right: 16,
            bottom: 170 + MediaQuery.of(context).padding.bottom,
            child: AnimatedScale(
              scale: _follow ? 0 : 1,
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOutBack,
              child: GlassIconButton(
                icon: Icons.navigation_rounded,
                tooltip: 'Follow me',
                onTap: () {
                  setState(() => _follow = true);
                  if (pos != null) {
                    _mover.animateToVisible(LatLng(pos.lat, pos.lon), 17,
                        topInset: _topInset, bottomInset: _bottomInset);
                  }
                },
              ),
            ),
          ),
          if (!_loopDone)
            Align(
              alignment: Alignment.bottomCenter,
              child: KeyedSubtree(key: _controlsKey, child: _controls(status)),
            )
          else
            Positioned(
              left: 16,
              right: 16,
              bottom: 20 + MediaQuery.of(context).padding.bottom,
              child: _LoopCompleteCard(
                countdown: _countdown,
                onFinish: _finishLoopNow,
                onKeepGoing: _keepGoing,
              )
                  .animate()
                  .fadeIn(duration: 300.ms)
                  .slideY(begin: 0.5, end: 0, curve: Curves.easeOutBack)
                  .then()
                  .shimmer(
                      duration: 1200.ms,
                      color: AppColors.lime.withValues(alpha: 0.35)),
            ),
        ]),
      ),
    );
  }

  Widget _waitingCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(children: [
        Icon(
            _startError == null
                ? Icons.satellite_alt_rounded
                : Icons.error_outline_rounded,
            color: _startError == null ? AppColors.lime : AppColors.coral),
        const SizedBox(width: 12),
        Expanded(
          child:
              Text(_startError ?? 'Getting a GPS fix…', style: AppText.body()),
        ),
      ]),
    )
        .animate(onPlay: (c) => c.repeat(reverse: true))
        .fade(begin: 1, end: 0.6, duration: 900.ms);
  }

  Widget _controls(RunStatus status) {
    final bottom = MediaQuery.of(context).padding.bottom;
    final paused = status == RunStatus.paused;
    return Padding(
      padding: EdgeInsets.only(bottom: 28 + bottom),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 350),
        switchInCurve: Curves.easeOutBack,
        transitionBuilder: (c, a) => FadeTransition(
            opacity: a, child: ScaleTransition(scale: a, child: c)),
        child: paused
            ? Row(
                key: const ValueKey('paused'),
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Column(mainAxisSize: MainAxisSize.min, children: [
                    HoldToConfirmButton(
                        icon: Icons.stop_rounded, onConfirmed: _finish),
                    const SizedBox(height: 8),
                    Text('HOLD TO FINISH',
                        style: AppText.label(color: AppColors.coral)),
                  ]),
                  const SizedBox(width: 36),
                  Column(mainAxisSize: MainAxisSize.min, children: [
                    _BigRoundButton(
                        icon: Icons.play_arrow_rounded, onTap: _session.resume),
                    const SizedBox(height: 8),
                    Text('RESUME', style: AppText.label(color: AppColors.lime)),
                  ]),
                ],
              )
            : Column(
                key: const ValueKey('running'),
                mainAxisSize: MainAxisSize.min,
                children: [
                    _BigRoundButton(
                      icon: Icons.pause_rounded,
                      onTap: status == RunStatus.idle ? null : _session.pause,
                    ),
                    const SizedBox(height: 8),
                    Text(
                        status == RunStatus.autoPaused
                            ? 'AUTO-PAUSED · MOVE TO RESUME'
                            : 'PAUSE',
                        style: AppText.label(
                            color: status == RunStatus.autoPaused
                                ? AppColors.cyan
                                : AppColors.textSecondary)),
                  ]),
      ),
    );
  }
}

class _BigRoundButton extends StatefulWidget {
  const _BigRoundButton({required this.icon, this.onTap});
  final IconData icon;
  final VoidCallback? onTap;

  @override
  State<_BigRoundButton> createState() => _BigRoundButtonState();
}

class _BigRoundButtonState extends State<_BigRoundButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _pressed ? 0.92 : 1,
        duration: const Duration(milliseconds: 120),
        child: Container(
          width: 92,
          height: 92,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: AppColors.accentGradient,
            boxShadow: [
              BoxShadow(
                  color: AppColors.lime.withValues(alpha: 0.45),
                  blurRadius: 30,
                  spreadRadius: 2)
            ],
          ),
          child: Icon(widget.icon, size: 44, color: Colors.black),
        ),
      ),
    );
  }
}

class _OffRouteBanner extends StatelessWidget {
  const _OffRouteBanner({required this.visible, this.meters});
  final bool visible;
  final double? meters;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 350),
      transitionBuilder: (c, a) => SizeTransition(
        sizeFactor: CurvedAnimation(parent: a, curve: Curves.easeOutCubic),
        child: FadeTransition(opacity: a, child: c),
      ),
      child: !visible
          ? const SizedBox.shrink(key: ValueKey('on'))
          : Container(
              key: const ValueKey('off'),
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: AppColors.coral.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.coral),
              ),
              child: Row(children: [
                const Icon(Icons.wrong_location_rounded, color: AppColors.coral)
                    .animate(onPlay: (c) => c.repeat(reverse: true))
                    .scaleXY(begin: 1, end: 1.2, duration: 600.ms),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Off route${meters == null ? '' : ' · ${meters!.round()} m'} — head back to the line',
                    style: AppText.body(color: AppColors.coral),
                  ),
                ),
              ]),
            ),
    );
  }
}

class _SplitToast extends StatelessWidget {
  const _SplitToast({this.split});
  final Split? split;

  @override
  Widget build(BuildContext context) {
    final s = split;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 400),
      transitionBuilder: (c, a) => ScaleTransition(
        scale: CurvedAnimation(parent: a, curve: Curves.easeOutBack),
        child: FadeTransition(opacity: a, child: c),
      ),
      child: s == null
          ? const SizedBox.shrink(key: ValueKey('none'))
          : Container(
              key: ValueKey(s.index),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              decoration: BoxDecoration(
                gradient: AppColors.accentGradient,
                borderRadius: BorderRadius.circular(22),
                boxShadow: [
                  BoxShadow(
                      color: AppColors.lime.withValues(alpha: 0.4),
                      blurRadius: 20)
                ],
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.flag_rounded, color: Colors.black, size: 18),
                const SizedBox(width: 8),
                Text(
                    'KM ${s.index}  ·  ${formatPace(s.duration.inSeconds.toDouble())}',
                    style: AppText.display(17, color: Colors.black)),
              ]),
            ),
    );
  }
}

/// Slides up when the planned loop is done: celebrate, then finish or keep going.
class _LoopCompleteCard extends StatelessWidget {
  const _LoopCompleteCard(
      {required this.countdown,
      required this.onFinish,
      required this.onKeepGoing});

  /// Seconds left before auto-finish, or null when auto-finish is off.
  final int? countdown;
  final VoidCallback onFinish;
  final VoidCallback onKeepGoing;

  @override
  Widget build(BuildContext context) {
    final n = countdown;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.97),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: AppColors.lime.withValues(alpha: 0.6)),
        boxShadow: [
          BoxShadow(
              color: AppColors.lime.withValues(alpha: 0.25), blurRadius: 30)
        ],
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          const LoopMark(color: AppColors.lime, width: 36)
              .animate(onPlay: (c) => c.repeat(reverse: true))
              .scaleXY(
                  begin: 1,
                  end: 1.12,
                  duration: 700.ms,
                  curve: Curves.easeInOut),
          const SizedBox(width: 14),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Loop complete!', style: AppText.display(24)),
              const SizedBox(height: 4),
              Text(
                n == null
                    ? 'Nice work. Finish now or keep going.'
                    : 'Finishing in $n s…',
                style: AppText.body(color: AppColors.textSecondary, size: 13),
              ),
            ]),
          ),
          if (n != null)
            SizedBox(
              width: 46,
              height: 46,
              child: Stack(alignment: Alignment.center, children: [
                TweenAnimationBuilder<double>(
                  tween: Tween(end: n / 10),
                  duration: const Duration(milliseconds: 900),
                  builder: (_, v, __) => CircularProgressIndicator(
                    value: v,
                    strokeWidth: 4,
                    color: AppColors.lime,
                    backgroundColor: AppColors.surfaceHigh,
                  ),
                ),
                Text('$n', style: AppText.display(18, color: AppColors.lime)),
              ]),
            ),
        ]),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(
            child: SizedBox(
              height: 58,
              child: OutlinedButton(
                onPressed: onKeepGoing,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.textPrimary,
                  side: const BorderSide(color: AppColors.border, width: 1.5),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(29)),
                ),
                child: Text('Keep going',
                    style: AppText.display(16, weight: FontWeight.w600)),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: GradientActionButton(
                label: 'Finish',
                icon: Icons.check_rounded,
                onPressed: onFinish),
          ),
        ]),
      ]),
    );
  }
}
