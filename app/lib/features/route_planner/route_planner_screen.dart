import 'dart:convert';
import 'dart:ui' show ImageFilter;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../core/api_client.dart';
import '../../core/config.dart';
import '../../core/format.dart';
import '../../core/map_animator.dart';
import '../../core/map_tiles.dart';
import '../../core/settings.dart';
import '../../core/theme.dart';
import '../../core/tile_cache.dart';
import '../../core/tile_sources.dart';
import '../../core/widgets/animated_loop_logo.dart';
import '../../core/widgets/glass_icon_button.dart';
import '../../core/widgets/gradient_action_button.dart';
import '../../core/widgets/pulsing_marker.dart';
import '../../data/run_database.dart';
import '../history/history_screen.dart';
import '../run_tracker/run_tracker_screen.dart';
import 'gpx_import.dart';
import 'location_service.dart';
import 'loop_models.dart';
import 'widgets/countdown_overlay.dart';
import 'widgets/distance_picker.dart';
import 'widgets/mode_toggle.dart';
import 'widgets/place_search_sheet.dart';
import 'widgets/route_carousel.dart';
import 'widgets/saved_loops_sheet.dart';

enum ServerState { waking, ready, offline }

class RoutePlannerScreen extends StatefulWidget {
  const RoutePlannerScreen({super.key});

  @override
  State<RoutePlannerScreen> createState() => _RoutePlannerScreenState();
}

class _RoutePlannerScreenState extends State<RoutePlannerScreen>
    with TickerProviderStateMixin {
  final _map = MapController();
  late final _mover = MapAnimator(this, _map);
  final _api = ApiClient();
  final _distance = const Distance();

  /// Draws the loops in after they arrive.
  late final AnimationController _reveal = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1200));

  /// Moves the "runner" dot around the selected loop.
  late final AnimationController _runner =
      AnimationController(vsync: this, duration: const Duration(seconds: 9));

  bool _mapReady = false;

  /// Bottom sheet, measured so the map can keep things above it.
  final _panelKey = GlobalKey();
  LatLng? _start;
  bool _startIsGps = false;

  /// The user chose the start themselves (long-press, search, saved loop, GPX):
  /// a late GPS fix must not move it.
  bool _userPickedStart = false;

  /// Showing the cached location while the real fix is being fetched.
  bool _refiningLocation = false;
  double _distanceKm = 3;
  TravelMode _mode = TravelMode.run;
  int _variant = 0;

  bool _loading = false;
  ServerState _server = ServerState.waking;
  List<LoopOption> _options = [];
  int _selected = 0;
  List<double> _cum = const []; // cumulative metres along the selected loop
  Map<String, int> _savedIds = {}; // route key -> saved_routes.id

  @override
  void initState() {
    super.initState();
    // Open instantly at the last known location; the real fix follows in the background.
    final s = AppSettings.instance;
    if (s.lastLat != null && s.lastLon != null) {
      _start = LatLng(s.lastLat!, s.lastLon!);
      _startIsGps = true;
      _refiningLocation = true;
    }
    _wakeServer();
    _refreshSaved();
    TileSources.instance.addListener(_onTilesChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => _locate());
  }

  void _onTilesChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    TileSources.instance.removeListener(_onTilesChanged);
    _reveal.dispose();
    _runner.dispose();
    _mover.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------- actions

  Future<void> _refreshSaved() async {
    final list = await RunDatabase.instance.listSavedRoutes();
    if (mounted) {
      setState(() => _savedIds = {for (final r in list) r.key: r.id});
    }
  }

  String? get _selectedKey => (_start == null || _options.isEmpty)
      ? null
      : SavedRoute.keyFor(_start!, _options[_selected]);

  Future<void> _toggleSave() async {
    final key = _selectedKey;
    if (key == null) return;
    final existing = _savedIds[key];
    if (existing != null) {
      await RunDatabase.instance.deleteSavedRoute(existing);
      _toast('Removed from saved loops');
    } else {
      final o = _options[_selected];
      final now = DateTime.now();
      await RunDatabase.instance.saveRoute(
        name:
            '${formatDistance(o.distanceM)} ${_mode == TravelMode.run ? 'run' : 'walk'} · ${now.day} ${formatMonth(now)}',
        mode: _mode,
        start: _start!,
        option: o,
      );
      _toast('Saved to your loops');
    }
    await _refreshSaved();
  }

  Future<void> _openSaved() async {
    final r = await showSavedLoops(context);
    if (r == null || !mounted) return;
    setState(() {
      _start = r.start;
      _startIsGps = false;
      _userPickedStart = true;
      _mode = r.mode;
      _distanceKm = ((r.option.targetM / 1000) * 2).round() / 2;
      _options = [r.option];
      _selected = 0;
    });
    await _refreshSaved();
    _onSelectionChanged(reveal: true);
  }

  Future<void> _importGpx() async {
    try {
      final f = await FilePicker.pickFile(type: FileType.any);
      if (f == null) return;
      if (!f.name.toLowerCase().endsWith('.gpx')) {
        _toast('Please pick a .gpx file.');
        return;
      }
      final bytes = await f.readAsBytes();
      final gpx = parseGpx(utf8.decode(bytes, allowMalformed: true));
      if (gpx.points.length < 2) {
        _toast('No track or route points found in that file.');
        return;
      }
      final pts = [for (final p in gpx.points) LatLng(p.lat, p.lon)];
      final dist = gpx.distanceM;
      final pace = _mode == TravelMode.run ? runPaceSPerKm : walkPaceSPerKm;
      final option = LoopOption(
        id: 'gpx-${DateTime.now().millisecondsSinceEpoch}',
        seed: (pts.length * 7919 + dist.round()) % 1000000,
        distanceM: dist,
        targetM: dist.round(),
        ascentM: gpx.ascentM,
        estDurationS: (dist / 1000 * pace).round(),
        overlapRatio: 0,
        points: pts,
      );
      if (!mounted) return;
      setState(() {
        _start = pts.first;
        _startIsGps = false;
        _userPickedStart = true;
        _distanceKm =
            ((dist / 1000 * 2).round() / 2).clamp(0.5, 21.0).toDouble();
        _options = [option];
        _selected = 0;
      });
      _onSelectionChanged(reveal: true);
      _toast('Imported ${gpx.name ?? 'route'} · ${formatDistance(dist)}');
    } catch (e) {
      _toast('Could not import: $e');
    }
  }

  Future<void> _freeRun() async {
    final start = _start;
    if (start != null) {
      TileCache.instance.prefetchRoute([start],
          retina: RetinaMode.isHighDensity(context),
          zooms: const [14, 15, 16],
          paddingM: 1500);
    }
    await showCountdown(context);
    if (!mounted) return;
    await Navigator.of(context).push(PageRouteBuilder(
      transitionDuration: const Duration(milliseconds: 500),
      pageBuilder: (_, __, ___) => RunTrackerScreen(mode: _mode),
      transitionsBuilder: (_, a, __, child) =>
          FadeTransition(opacity: a, child: child),
    ));
  }

  Future<void> _wakeServer() async {
    if (_server != ServerState.waking) {
      setState(() => _server = ServerState.waking);
    }
    final ok = await _api.warmUp();
    if (mounted) {
      setState(() => _server = ok ? ServerState.ready : ServerState.offline);
    }
  }

  /// Location strategy for a fast-feeling start:
  ///  1. map already opened at the last saved location (initState),
  ///  2. the OS's cached fix (near-instant) refines it,
  ///  3. a fresh GPS fix refines it again; the map glides there if it moved.
  /// A start point the user picked themselves is never overridden.
  Future<void> _locate({bool userTapped = false}) async {
    if (!userTapped) {
      final quick = await LocationService.lastKnown();
      if (quick != null) _applyFix(quick, userTapped: false);
    } else {
      setState(() => _refiningLocation = true);
    }
    try {
      _applyFix(await LocationService.current(), userTapped: userTapped);
    } catch (e) {
      if (userTapped || _start == null) _toast(e.toString());
    } finally {
      if (mounted) setState(() => _refiningLocation = false);
    }
  }

  void _applyFix(LatLng p, {required bool userTapped}) {
    AppSettings.instance.saveLastLocation(p.latitude, p.longitude);
    if (!mounted) return;
    if (!userTapped && (_userPickedStart || _options.isNotEmpty)) return;
    final prev = _start;
    if (!userTapped && prev != null && _distance.distance(prev, p) < 25) {
      setState(() {
        _start = p; // same spot: update quietly, no camera jump
        _startIsGps = true;
      });
      return;
    }
    _setStart(p, gps: true);
  }

  // ------------------------------------------------- keeping things visible

  /// Height of the header area at the top (status bar + title row + chip).
  double get _topInset => MediaQuery.paddingOf(context).top + 72;

  /// Current height of the bottom sheet (falls back to an estimate before layout).
  double get _panelHeight {
    final box = _panelKey.currentContext?.findRenderObject() as RenderBox?;
    return (box != null && box.hasSize)
        ? box.size.height
        : MediaQuery.sizeOf(context).height * 0.55;
  }

  /// The sheet animates its height for ~380 ms when switching views.
  Future<void> _panelSettled() =>
      Future.delayed(const Duration(milliseconds: 430));

  /// Centre [p] in the visible strip between the header and the bottom sheet.
  void _focusOn(LatLng p, {bool animate = true}) {
    if (!_mapReady || !mounted) return;
    if (animate) {
      _mover.animateToVisible(p, 15.5,
          topInset: _topInset, bottomInset: _panelHeight);
    } else {
      _mover.jumpToVisible(p, 15.5,
          topInset: _topInset, bottomInset: _panelHeight);
    }
  }

  void _setStart(LatLng p, {bool gps = false}) {
    final panelWillChange = _options.isNotEmpty;
    setState(() {
      _start = p;
      _startIsGps = gps;
      _userPickedStart = !gps;
      _options = [];
      _variant = 0;
    });
    _runner.stop();
    if (panelWillChange) {
      _panelSettled().then((_) => _focusOn(p));
    } else {
      _focusOn(p);
    }
  }

  Future<void> _generate({bool shuffle = false}) async {
    final start = _start;
    if (start == null) {
      _toast('Long-press the map to drop a start point.');
      return;
    }
    setState(() {
      _loading = true;
      if (shuffle) _variant++;
    });
    try {
      final res = await _api.generateLoops(
        lat: start.latitude,
        lon: start.longitude,
        distanceM: (_distanceKm * 1000).round(),
        mode: _mode,
        variant: _variant,
      );
      if (!mounted) return;
      setState(() {
        _options = res.options;
        _selected = 0;
        _server = ServerState.ready;
      });
      _onSelectionChanged(reveal: true);
    } catch (e) {
      _toast(e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _select(int i) {
    if (i == _selected) return;
    setState(() => _selected = i);
    _onSelectionChanged();
  }

  void _onSelectionChanged({bool reveal = false}) {
    if (_options.isEmpty) return;
    final pts = _options[_selected].points;
    final cum = List<double>.filled(pts.length, 0);
    for (var i = 1; i < pts.length; i++) {
      cum[i] = cum[i - 1] + _distance.distance(pts[i - 1], pts[i]);
    }
    _cum = cum;
    if (reveal) _reveal.forward(from: 0);
    _runner.repeat();
    _fitLoop(pts, afterPanelChange: reveal);
  }

  /// Fit the loop into the visible strip; when the sheet is about to change
  /// height (first results), wait for it so the measured height is right.
  Future<void> _fitLoop(List<LatLng> pts,
      {bool afterPanelChange = false}) async {
    if (afterPanelChange) await _panelSettled();
    if (!mounted || !_mapReady) return;
    _mover.animateFit(
      LatLngBounds.fromPoints(pts),
      EdgeInsets.fromLTRB(40, _topInset + 8, 40, _panelHeight + 20),
    );
  }

  void _back() {
    setState(() => _options = []);
    _runner.stop();
    final start = _start;
    if (start != null) _panelSettled().then((_) => _focusOn(start));
  }

  Future<void> _search() async {
    final place = await showPlaceSearch(context, _api, _start);
    if (place != null) _setStart(place.point);
  }

  Future<void> _startRun() async {
    final option = _options[_selected];
    final color =
        AppColors.routeColors[_selected % AppColors.routeColors.length];
    _runner.stop();
    // Save the map around the loop for offline use (continues in the background).
    TileCache.instance.prefetchRoute(option.points,
        retina: RetinaMode.isHighDensity(context));
    await showCountdown(context);
    if (!mounted) return;
    await Navigator.of(context).push(PageRouteBuilder(
      transitionDuration: const Duration(milliseconds: 500),
      pageBuilder: (_, __, ___) => RunTrackerScreen(
        mode: _mode,
        route: option.points,
        targetM: option.targetM,
        routeColor: color,
      ),
      transitionsBuilder: (_, a, __, child) =>
          FadeTransition(opacity: a, child: child),
    ));
    if (mounted && _options.isNotEmpty) _runner.repeat();
  }

  void _openHistory() {
    Navigator.of(context).push(PageRouteBuilder(
      transitionDuration: const Duration(milliseconds: 450),
      pageBuilder: (_, __, ___) => const HistoryScreen(),
      transitionsBuilder: (_, a, __, child) => FadeTransition(
        opacity: a,
        child: SlideTransition(
          position: Tween(begin: const Offset(0.08, 0), end: Offset.zero)
              .animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
          child: child,
        ),
      ),
    ));
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  // ---------------------------------------------------------------- map layers

  List<LatLng> _partial(List<LatLng> pts, double t) {
    final n = (pts.length * t).ceil().clamp(2, pts.length).toInt();
    return pts.sublist(0, n);
  }

  List<Polyline> _polylines() {
    if (_options.isEmpty) return const [];
    final t = Curves.easeInOutCubic.transform(_reveal.value);
    final lines = <Polyline>[];
    for (var i = 0; i < _options.length; i++) {
      if (i == _selected) continue;
      lines.add(Polyline(
        points: _partial(_options[i].points, t),
        strokeWidth: 3,
        color: AppColors.routeColors[i % AppColors.routeColors.length]
            .withValues(alpha: 0.35),
      ));
    }
    final c = AppColors.routeColors[_selected % AppColors.routeColors.length];
    final sel = _partial(_options[_selected].points, t);
    lines
      ..add(Polyline(
          points: sel, strokeWidth: 18, color: c.withValues(alpha: 0.16)))
      ..add(Polyline(points: sel, strokeWidth: 5, color: c));
    return lines;
  }

  LatLng? _runnerPoint() {
    if (_options.isEmpty || _cum.length < 2 || !_reveal.isCompleted) {
      return null;
    }
    final pts = _options[_selected].points;
    final target = _runner.value * _cum.last;
    // First index with _cum[i] >= target (binary search: this runs every frame).
    var lo = 1, hi = _cum.length - 1;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (_cum[mid] < target) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    final i = lo;
    final segLen = _cum[i] - _cum[i - 1];
    final f = segLen <= 0 ? 0.0 : (target - _cum[i - 1]) / segLen;
    final a = pts[i - 1], b = pts[i];
    return LatLng(a.latitude + (b.latitude - a.latitude) * f,
        a.longitude + (b.longitude - a.longitude) * f);
  }

  // ---------------------------------------------------------------- UI

  @override
  Widget build(BuildContext context) {
    final selColor =
        AppColors.routeColors[_selected % AppColors.routeColors.length];
    // System back while the loop picker is open returns to the planner
    // (same as the in-app back arrow) instead of closing the app.
    return PopScope(
      canPop: _options.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _options.isNotEmpty) _back();
      },
      child: Scaffold(
        body: Stack(children: [
          FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter: _start ?? const LatLng(20.5937, 78.9629),
              initialZoom: _start != null ? 15.5 : 4,
              backgroundColor: AppColors.bg,
              maxZoom: 20, // closer than street level adds nothing
              backgroundGridOptions:
                  null, // plain dark background instead of a grid while tiles load
              interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
              onLongPress: (_, p) => _setStart(p),
              onMapReady: () {
                _mapReady = true;
                // The map opened centred on the screen; nudge the start point up
                // into the visible strip once the sheet has its size.
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  final s = _start;
                  if (s != null && _options.isEmpty) {
                    _focusOn(s, animate: false);
                  }
                });
              },
            ),
            children: [
              const AppTileLayer(),
              AnimatedBuilder(
                animation: _reveal,
                builder: (_, __) => PolylineLayer(polylines: _polylines()),
              ),
              AnimatedBuilder(
                animation: _runner,
                builder: (_, __) {
                  final p = _runnerPoint();
                  if (p == null) return const SizedBox.shrink();
                  return MarkerLayer(markers: [
                    Marker(
                      point: p,
                      width: 18,
                      height: 18,
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          border: Border.all(color: selColor, width: 4),
                          boxShadow: [
                            BoxShadow(
                                color: selColor.withValues(alpha: 0.8),
                                blurRadius: 12)
                          ],
                        ),
                      ),
                    ),
                  ]);
                },
              ),
              if (_start != null)
                MarkerLayer(markers: [
                  Marker(
                    point: _start!,
                    width: 90,
                    height: 90,
                    child: PulsingMarker(
                      color: AppColors.lime,
                      size: 90,
                      icon: _startIsGps ? null : Icons.flag_rounded,
                    ),
                  ),
                ]),
            ],
          ),
          // top scrim so the header stays readable over the map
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
                child: SizedBox(height: 150),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Column(children: [
                _header(),
                const SizedBox(height: 12),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  transitionBuilder: (c, a) => FadeTransition(
                    opacity: a,
                    child: SizeTransition(sizeFactor: a, child: c),
                  ),
                  child: _statusChip(),
                ),
              ]),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: KeyedSubtree(key: _panelKey, child: _panel(context)),
          ),
        ]),
      ),
    );
  }

  Widget _header() {
    return Row(children: [
      const AnimatedLoopLogo(size: 38, duration: Duration(milliseconds: 900)),
      const SizedBox(width: 10),
      Text('LoopRun', style: AppText.display(24)),
      const Spacer(),
      GlassIconButton(
          icon: Icons.history_rounded,
          tooltip: 'Your activities',
          onTap: _openHistory),
      const SizedBox(width: 10),
      GlassIconButton(
          icon: Icons.search_rounded,
          tooltip: 'Search a place',
          onTap: _search),
      const SizedBox(width: 10),
      GlassIconButton(
          icon: Icons.my_location_rounded,
          tooltip: 'My location',
          onTap: () => _locate(userTapped: true)),
    ])
        .animate()
        .fadeIn(duration: 500.ms)
        .slideY(begin: -0.6, end: 0, curve: Curves.easeOutCubic);
  }

  Widget _statusChip() {
    String? text;
    Widget? lead;
    VoidCallback? onTap;
    if (_server == ServerState.waking) {
      text = 'Waking up server…';
      lead = const AnimatedLoopLogo(size: 22, repeat: true);
    } else if (_server == ServerState.offline) {
      text = 'Server unreachable · tap to retry';
      lead =
          const Icon(Icons.cloud_off_rounded, size: 16, color: AppColors.coral);
      onTap = _wakeServer;
    } else if (TileSources.instance.allFailed) {
      text =
          'Map tiles unavailable (${TileSources.instance.lastError ?? 'unknown'}) · tap to retry';
      lead = const Icon(Icons.layers_clear_rounded,
          size: 16, color: AppColors.coral);
      onTap = () {
        TileSources.instance.retry();
        TileCache.instance.probeSources();
      };
    } else if (_start == null) {
      text = 'Locating you… or long-press the map';
      lead =
          const Icon(Icons.touch_app_rounded, size: 16, color: AppColors.lime);
    } else if (_refiningLocation && !_userPickedStart) {
      text = 'Updating your location…';
      lead = const AnimatedLoopLogo(size: 22, repeat: true);
    }
    if (text == null) return const SizedBox.shrink(key: ValueKey('none'));
    return GestureDetector(
      key: ValueKey(text),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: AppColors.surface.withValues(alpha: 0.92),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          lead!,
          const SizedBox(width: 10),
          Text(text, style: AppText.body(size: 13)),
        ]),
      ),
    );
  }

  Widget _panel(BuildContext context) {
    final bottomInset = MediaQuery.of(context).padding.bottom;
    return RepaintBoundary(
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: Container(
            padding: EdgeInsets.fromLTRB(20, 10, 20, 12 + bottomInset),
            decoration: BoxDecoration(
              color: AppColors.surface.withValues(alpha: 0.86),
              border: const Border(top: BorderSide(color: AppColors.border)),
            ),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(2)),
              ),
              const SizedBox(height: 14),
              AnimatedSize(
                duration: const Duration(milliseconds: 380),
                curve: Curves.easeOutCubic,
                alignment: Alignment.bottomCenter,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 380),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (c, a) => FadeTransition(
                    opacity: a,
                    child: SlideTransition(
                      position:
                          Tween(begin: const Offset(0, 0.08), end: Offset.zero)
                              .animate(a),
                      child: c,
                    ),
                  ),
                  child: _options.isEmpty ? _planView() : _chooseView(),
                ),
              ),
              const SizedBox(height: 10),
              // Always one line: shrinks slightly on narrow screens instead of wrapping.
              SizedBox(
                width: double.infinity,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    TileSources.instance.current.attribution,
                    maxLines: 1,
                    softWrap: false,
                    style:
                        AppText.body(color: AppColors.textSecondary, size: 10),
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
    )
        .animate()
        .slideY(begin: 1, end: 0, duration: 650.ms, curve: Curves.easeOutCubic);
  }

  Widget _planView() {
    return Column(
      key: const ValueKey('plan'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ModeToggle(value: _mode, onChanged: (m) => setState(() => _mode = m)),
        const SizedBox(height: 18),
        DistancePicker(
          valueKm: _distanceKm,
          mode: _mode,
          onChanged: (v) => setState(() => _distanceKm = v),
        ),
        const SizedBox(height: 18),
        GradientActionButton(
          label: 'Find my loops',
          icon: Icons.route_rounded,
          loading: _loading,
          loadingLabel: _server == ServerState.ready
              ? 'Finding loops…'
              : 'Waking server…',
          onPressed: _generate,
        ),
        const SizedBox(height: 6),
        Row(children: [
          Expanded(
            flex: 4,
            child: _secondaryAction(
              Icons.all_inclusive_rounded,
              'Free ${_mode == TravelMode.run ? 'run' : 'walk'}',
              _freeRun,
            ),
          ),
          Expanded(
              flex: 3,
              child: _secondaryAction(
                  Icons.favorite_border_rounded, 'Saved', _openSaved)),
          Expanded(
              flex: 3,
              child: _secondaryAction(
                  Icons.file_open_outlined, 'GPX', _importGpx)),
        ]),
      ],
    );
  }

  /// Small text+icon action under "Find my loops"; always a single line
  /// (shrinks slightly on very narrow screens instead of wrapping).
  Widget _secondaryAction(IconData icon, String label, VoidCallback onPressed) {
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: AppColors.textPrimary,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 18),
          const SizedBox(width: 6),
          Text(label,
              maxLines: 1, softWrap: false, style: AppText.body(size: 14)),
        ]),
      ),
    );
  }

  Widget _chooseView() {
    return Column(
      key: const ValueKey('choose'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [
          GlassIconButton(
              icon: Icons.arrow_back_rounded,
              size: 42,
              tooltip: 'Back',
              onTap: _back),
          const SizedBox(width: 12),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('PICK YOUR LOOP', style: AppText.label()),
              const SizedBox(height: 4),
              Text(
                  '${formatDistance(_distanceKm * 1000)} · ${_mode == TravelMode.run ? 'Run' : 'Walk'}',
                  style: AppText.display(18)),
            ]),
          ),
          GlassIconButton(
            size: 42,
            tooltip: 'Save loop',
            onTap: _toggleSave,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              transitionBuilder: (c, a) => ScaleTransition(
                scale: CurvedAnimation(parent: a, curve: Curves.elasticOut),
                child: c,
              ),
              child: _savedIds.containsKey(_selectedKey)
                  ? const Icon(Icons.favorite_rounded,
                      key: ValueKey('saved'), size: 20, color: AppColors.coral)
                  : const Icon(Icons.favorite_border_rounded,
                      key: ValueKey('unsaved'),
                      size: 20,
                      color: AppColors.textPrimary),
            ),
          ),
          const SizedBox(width: 8),
          GlassIconButton(
            size: 42,
            tooltip: 'Shuffle',
            onTap: _loading ? null : () => _generate(shuffle: true),
            child: _loading
                ? const AnimatedLoopLogo(size: 22, repeat: true)
                : const Icon(Icons.shuffle_rounded,
                    size: 20, color: AppColors.textPrimary),
          ),
        ]),
        const SizedBox(height: 14),
        SizedBox(
          height: 150,
          child: RouteCarousel(
            key: ValueKey('carousel-$_variant'),
            options: _options,
            selected: _selected,
            onSelected: _select,
          ),
        ),
        const SizedBox(height: 16),
        GradientActionButton(
          label: _mode == TravelMode.run ? 'Start run' : 'Start walk',
          icon: Icons.play_arrow_rounded,
          onPressed: _startRun,
        ),
      ],
    );
  }
}
