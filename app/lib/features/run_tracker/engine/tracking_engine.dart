import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;

import 'geo.dart';

/// A raw location reading (from GPS).
class LocationFix {
  const LocationFix({
    required this.lat,
    required this.lon,
    required this.time,
    this.accuracy = 5,
    this.speed = -1,
    this.altitude,
  });

  final double lat;
  final double lon;
  final DateTime time;

  /// Horizontal accuracy in metres (smaller is better).
  final double accuracy;

  /// Speed in m/s reported by the device, or <= 0 if unknown.
  final double speed;
  final double? altitude;

  GeoPoint get point => GeoPoint(lat, lon);
}

class TrackingConfig {
  const TrackingConfig({
    this.maxAccuracyM = 25,
    this.maxSpeedMps = 12,
    this.minMoveM = 3,
    this.autoPause = true,
    this.autoPauseSpeedMps = 0.6,
    this.autoResumeSpeedMps = 1.2,
    this.autoResumeDistanceM = 10,
    this.autoPauseAfter = const Duration(seconds: 10),
    this.offRouteM = 40,
    this.backOnRouteM = 25,
    this.offRouteAfter = const Duration(seconds: 8),
    this.paceWindow = const Duration(seconds: 30),
    this.splitM = 1000,
    this.loopCompleteProgress = 0.97,
    this.loopCompleteRadiusM = 35,
  });

  final double maxAccuracyM;
  final double maxSpeedMps;
  final double minMoveM;
  final bool autoPause;
  final double autoPauseSpeedMps;
  final double autoResumeSpeedMps;
  final double autoResumeDistanceM;
  final Duration autoPauseAfter;
  final double offRouteM;
  final double backOnRouteM;
  final Duration offRouteAfter;
  final Duration paceWindow;
  final double splitM;

  /// A planned loop counts as complete once this much of it is done and the
  /// runner is back within [loopCompleteRadiusM] of the start (or almost all
  /// of the loop is done, in case GPS never gets that close to the start).
  final double loopCompleteProgress;
  final double loopCompleteRadiusM;
}

enum RunStatus { idle, running, paused, autoPaused, finished }

class Split {
  const Split(this.index, this.duration);

  /// 1-based kilometre number.
  final int index;
  final Duration duration;
}

/// A fix that passed filtering and is part of the recorded track.
class TrackPoint {
  const TrackPoint(this.fix, this.segment, this.distanceM);
  final LocationFix fix;

  /// Increments after every manual pause, so the map can draw gaps.
  final int segment;

  /// Cumulative distance at this point.
  final double distanceM;
}

class RunSnapshot {
  const RunSnapshot({
    required this.status,
    required this.distanceM,
    required this.movingTime,
    required this.elapsed,
    required this.currentPaceSPerKm,
    required this.avgPaceSPerKm,
    required this.splits,
    required this.position,
    required this.accuracyM,
    required this.offRoute,
    required this.offRouteM,
    required this.routeDoneM,
    required this.routeLengthM,
  });

  final RunStatus status;
  final double distanceM;
  final Duration movingTime;
  final Duration elapsed;
  final double? currentPaceSPerKm;
  final double? avgPaceSPerKm;
  final List<Split> splits;
  final GeoPoint? position;
  final double? accuracyM;
  final bool offRoute;
  final double? offRouteM;
  final double routeDoneM;
  final double? routeLengthM;

  double get progress => routeLengthM == null || routeLengthM! <= 0
      ? 0
      : (routeDoneM / routeLengthM!).clamp(0.0, 1.0);
}

/// Turns raw GPS fixes into run statistics.
///
/// Pipeline per fix: accuracy filter -> jump filter -> auto-pause ->
/// jitter filter -> accept (distance, splits, route progress / off-route).
class TrackingEngine {
  TrackingEngine(
      {List<GeoPoint>? route,
      this.config = const TrackingConfig(),
      DateTime Function()? clock})
      : matcher =
            (route != null && route.length >= 2) ? RouteMatcher(route) : null,
        _clock = clock ?? DateTime.now;

  final RouteMatcher? matcher;
  final TrackingConfig config;
  final DateTime Function() _clock;
  final _controller = StreamController<RunSnapshot>.broadcast();

  // Side-effect hooks (persistence, haptics, voice...)
  void Function(TrackPoint point)? onPoint;
  void Function(Split split)? onSplit;
  void Function(bool offRoute)? onOffRouteChanged;
  void Function(bool autoPaused)? onAutoPauseChanged;
  void Function()? onLoopComplete;

  RunStatus _status = RunStatus.idle;
  DateTime? _startedAt;
  DateTime? _endedAt;
  Duration _moving = Duration.zero;
  DateTime? _movingSince;
  double _distance = 0;
  LocationFix? _anchor;
  LocationFix? _last;
  int _segment = 0;
  final List<TrackPoint> _points = [];
  final List<Split> _splits = [];
  Duration _lastSplitMoving = Duration.zero;
  DateTime? _slowSince;
  int _jumps = 0;
  bool _offRoute = false;
  bool _loopComplete = false;
  DateTime? _offSince;
  double? _offRouteM;
  double _routeDone = 0;

  Stream<RunSnapshot> get snapshots => _controller.stream;
  RunStatus get status => _status;
  bool get loopComplete => _loopComplete;
  DateTime? get endedAt => _endedAt;

  /// Recorded track (read-only). [TrackPoint.segment] changes at manual pauses.
  late final List<TrackPoint> points = UnmodifiableListView(_points);

  Duration get movingTime {
    final since = _movingSince;
    return since == null ? _moving : _moving + _clock().difference(since);
  }

  // ------------------------------------------------------------ controls

  void start() {
    if (_status != RunStatus.idle) return;
    final now = _clock();
    _startedAt = now;
    _status = RunStatus.running;
    _movingSince = now;
    _emit();
  }

  void pause() {
    if (_status != RunStatus.running && _status != RunStatus.autoPaused) return;
    _stopMoving();
    _status = RunStatus.paused;
    _anchor = null; // next fix starts a fresh segment, the gap isn't counted
    _slowSince = null;
    _jumps = 0;
    _emit();
  }

  void resume() {
    if (_status != RunStatus.paused) return;
    _segment++;
    _status = RunStatus.running;
    _movingSince = _clock();
    _emit();
  }

  void finish() {
    if (_status == RunStatus.idle || _status == RunStatus.finished) return;
    _stopMoving();
    _status = RunStatus.finished;
    _endedAt = _clock();
    _emit();
  }

  /// Re-emit (call every second so timers tick in the UI).
  void refresh() => _emit();

  Future<void> dispose() => _controller.close();

  // ------------------------------------------------------------ pipeline

  void addFix(LocationFix f) {
    if (_status == RunStatus.idle || _status == RunStatus.finished) return;
    _last = f;

    if (f.accuracy > config.maxAccuracyM || _status == RunStatus.paused) {
      _emit();
      return;
    }

    final anchor = _anchor;
    if (anchor == null) {
      _accept(f, 0);
      _emit();
      return;
    }

    final dt = f.time.difference(anchor.time).inMilliseconds / 1000.0;
    if (dt <= 0) return;
    final d = haversineM(anchor.point, f.point);
    final computedSpeed = d / dt;
    if (computedSpeed > config.maxSpeedMps) {
      // GPS jump: ignore. Several in a row means the *anchor* was the bad fix,
      // so re-anchor here (without adding distance) instead of getting stuck.
      if (++_jumps >= 3) {
        _jumps = 0;
        _accept(f, 0);
      }
      _emit();
      return;
    }
    _jumps = 0;
    final speed = f.speed > 0 ? f.speed : computedSpeed;

    _updateAutoPause(f, speed, d);
    // Small tolerance: a move of exactly minMoveM counts (haversine rounding).
    if (_status == RunStatus.autoPaused || d < config.minMoveM - 0.01) {
      _emit();
      return;
    }

    _accept(f, d);
    _emit();
  }

  void _updateAutoPause(LocationFix f, double speed, double movedFromAnchor) {
    if (!config.autoPause) return;
    if (_status == RunStatus.running) {
      if (speed < config.autoPauseSpeedMps) {
        _slowSince ??= f.time;
        final slowFor = f.time.difference(_slowSince!);
        if (slowFor >= config.autoPauseAfter) {
          _stopMoving();
          // the slow stretch shouldn't count as moving time
          _moving -= slowFor;
          if (_moving.isNegative) _moving = Duration.zero;
          _status = RunStatus.autoPaused;
          onAutoPauseChanged?.call(true);
        }
      } else {
        _slowSince = null;
      }
    } else if (_status == RunStatus.autoPaused) {
      if (speed >= config.autoResumeSpeedMps ||
          movedFromAnchor >= config.autoResumeDistanceM) {
        _slowSince = null;
        _status = RunStatus.running;
        _movingSince = _clock();
        onAutoPauseChanged?.call(false);
      }
    }
  }

  void _accept(LocationFix f, double d) {
    _distance += d;
    _anchor = f;
    final tp = TrackPoint(f, _segment, _distance);
    _points.add(tp);
    onPoint?.call(tp);
    _checkSplits();
    _matchRoute(f);
  }

  void _checkSplits() {
    while (_distance >= (_splits.length + 1) * config.splitM) {
      final m = movingTime;
      final s = Split(_splits.length + 1, m - _lastSplitMoving);
      _lastSplitMoving = m;
      _splits.add(s);
      onSplit?.call(s);
    }
  }

  void _matchRoute(LocationFix f) {
    final m = matcher;
    if (m == null) return;
    final global = m.match(f.point)!;
    final windowed = m.match(f.point,
        fromAlong: math.max(0.0, _routeDone - 150), toAlong: _routeDone + 300);
    if (windowed != null &&
        windowed.distanceM <= config.offRouteM &&
        windowed.alongM > _routeDone) {
      _routeDone = windowed.alongM;
    }

    if (!_loopComplete && m.lengthM > 0) {
      final progress = _routeDone / m.lengthM;
      if (progress >= config.loopCompleteProgress &&
          (haversineM(f.point, m.points.first) <= config.loopCompleteRadiusM ||
              progress >= 0.995)) {
        _loopComplete = true;
        onLoopComplete?.call();
      }
    }

    final off = global.distanceM;
    _offRouteM = off;
    if (!_offRoute) {
      if (off > config.offRouteM) {
        _offSince ??= f.time;
        if (f.time.difference(_offSince!) >= config.offRouteAfter) {
          _offRoute = true;
          onOffRouteChanged?.call(true);
        }
      } else {
        _offSince = null;
      }
    } else if (off < config.backOnRouteM) {
      _offRoute = false;
      _offSince = null;
      onOffRouteChanged?.call(false);
    }
  }

  void _stopMoving() {
    final since = _movingSince;
    if (since != null) {
      _moving += _clock().difference(since);
      _movingSince = null;
    }
  }

  // ------------------------------------------------------------ snapshot

  double? _currentPace() {
    if (_status != RunStatus.running || _points.length < 2) return null;
    final last = _points.last;
    if (_clock().difference(last.fix.time) > const Duration(seconds: 15)) {
      return null;
    }
    final cutoff = last.fix.time.subtract(config.paceWindow);
    TrackPoint? first;
    for (var i = _points.length - 1; i >= 0; i--) {
      final p = _points[i];
      if (p.segment != last.segment || p.fix.time.isBefore(cutoff)) break;
      first = p;
    }
    if (first == null || identical(first, last)) return null;
    final d = last.distanceM - first.distanceM;
    final t = last.fix.time.difference(first.fix.time).inMilliseconds / 1000.0;
    if (d < 15 || t <= 0) return null;
    return t / (d / 1000);
  }

  RunSnapshot get snapshot {
    final moving = movingTime;
    final start = _startedAt;
    return RunSnapshot(
      status: _status,
      distanceM: _distance,
      movingTime: moving,
      elapsed: start == null
          ? Duration.zero
          : (_endedAt ?? _clock()).difference(start),
      currentPaceSPerKm: _currentPace(),
      avgPaceSPerKm: _distance >= 50
          ? (moving.inMilliseconds / 1000.0) / (_distance / 1000)
          : null,
      splits: List.unmodifiable(_splits),
      position: _last?.point,
      accuracyM: _last?.accuracy,
      offRoute: _offRoute,
      offRouteM: _offRouteM,
      routeDoneM: _routeDone,
      routeLengthM: matcher?.lengthM,
    );
  }

  void _emit() {
    if (!_controller.isClosed) _controller.add(snapshot);
  }
}
