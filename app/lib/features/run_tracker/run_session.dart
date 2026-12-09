import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../core/settings.dart';
import '../../data/run_database.dart';
import '../route_planner/location_service.dart';
import '../route_planner/loop_models.dart';
import 'engine/geo.dart';
import 'engine/tracking_engine.dart';
import 'voice_coach.dart';
import 'voice_phrases.dart';

sealed class RunEvent {}

class SplitEvent extends RunEvent {
  SplitEvent(this.split);
  final Split split;
}

/// The planned loop was completed (back at the start).
class LoopCompleteEvent extends RunEvent {}

class ErrorEvent extends RunEvent {
  ErrorEvent(this.message);
  final String message;
}

/// Glues GPS (foreground service), the tracking engine, the database and haptics.
class RunSession extends ChangeNotifier {
  RunSession({required this.mode, this.route, this.targetM})
      : engine = TrackingEngine(
          route: route?.map((p) => GeoPoint(p.latitude, p.longitude)).toList(),
          config: mode == TravelMode.run
              ? TrackingConfig(autoPause: AppSettings.instance.autoPause)
              : TrackingConfig(
                  autoPause: AppSettings.instance.autoPause,
                  maxSpeedMps: 6,
                  autoPauseSpeedMps: 0.35,
                  autoResumeSpeedMps: 0.8,
                ),
        ),
        voice = VoiceCoach(enabled: AppSettings.instance.voice);

  final TravelMode mode;
  final List<LatLng>? route;
  final int? targetM;
  final TrackingEngine engine;
  final VoiceCoach voice;
  bool _saidHalfway = false;
  final _db = RunDatabase.instance;
  final _events = StreamController<RunEvent>.broadcast();

  RunSnapshot? snapshot;
  int? activityId;
  StreamSubscription<Position>? _gps;
  StreamSubscription<RunSnapshot>? _snaps;
  Timer? _ticker;
  int _ticks = 0;
  bool _disposed = false;

  Stream<RunEvent> get events => _events.stream;

  bool get voiceOn => voice.enabled;

  void setVoice(bool on) {
    voice.enabled = on;
    if (!on) voice.stop();
    AppSettings.instance.setVoice(on);
    if (!_disposed) notifyListeners();
  }

  Future<void> start() async {
    await LocationService.ensurePermission();
    await voice.init();

    activityId = await _db.createActivity(
      startedAt: DateTime.now(),
      mode: mode.name,
      targetM: targetM,
      routeDistanceM: engine.matcher?.lengthM,
      route: route?.map((p) => [p.latitude, p.longitude]).toList(),
    );

    engine
      ..onPoint = _savePoint
      ..onSplit = (s) {
        HapticFeedback.heavyImpact();
        final id = activityId;
        if (id != null) _db.insertSplit(id, s.index, s.duration.inSeconds);
        voice.say(VoicePhrases.split(s,
            avgPaceSPerKm: engine.snapshot.avgPaceSPerKm));
        _events.add(SplitEvent(s));
      }
      ..onOffRouteChanged = (off) {
        if (off) {
          HapticFeedback.heavyImpact();
          Future.delayed(
              const Duration(milliseconds: 220), HapticFeedback.heavyImpact);
          voice.say(VoicePhrases.offRoute);
        } else {
          HapticFeedback.lightImpact();
          voice.say(VoicePhrases.backOnRoute);
        }
      }
      ..onLoopComplete = () {
        HapticFeedback.heavyImpact();
        Future.delayed(
            const Duration(milliseconds: 180), HapticFeedback.heavyImpact);
        Future.delayed(
            const Duration(milliseconds: 360), HapticFeedback.heavyImpact);
        voice.say(AppSettings.instance.autoFinish
            ? VoicePhrases.loopDoneFinishing
            : VoicePhrases.loopDone);
        _events.add(LoopCompleteEvent());
      }
      ..onAutoPauseChanged = (p) {
        HapticFeedback.mediumImpact();
        voice.say(p ? VoicePhrases.autoPaused : VoicePhrases.resumed);
      };

    _snaps = engine.snapshots.listen((s) {
      snapshot = s;
      if (s.routeLengthM != null) {
        if (!_saidHalfway && s.progress >= 0.5) {
          _saidHalfway = true;
          voice.say(VoicePhrases.halfway);
        }
      }
      if (!_disposed) notifyListeners();
    });
    engine.start();
    voice.say(VoicePhrases.start(
        loopM: engine.matcher?.lengthM, run: mode == TravelMode.run));

    _gps = Geolocator.getPositionStream(locationSettings: _locationSettings())
        .listen(
      (pos) => engine.addFix(LocationFix(
        lat: pos.latitude,
        lon: pos.longitude,
        time: pos.timestamp,
        accuracy: pos.accuracy,
        speed: pos.speed,
        altitude: pos.altitude,
      )),
      onError: (Object e) => _events.add(ErrorEvent('GPS error: $e')),
    );

    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      engine.refresh();
      if (++_ticks % 15 == 0) _checkpoint();
    });
  }

  void pause() {
    HapticFeedback.mediumImpact();
    engine.pause();
    voice.say(VoicePhrases.paused);
    _checkpoint();
  }

  void resume() {
    HapticFeedback.mediumImpact();
    engine.resume();
    voice.say(VoicePhrases.resumed);
  }

  /// Stops tracking and marks the activity done. Returns its id.
  Future<int?> finish() async {
    engine.finish();
    await _stopStreams();
    final s = engine.snapshot;
    final pos = s.position;
    if (pos != null) AppSettings.instance.saveLastLocation(pos.lat, pos.lon);
    voice.say(VoicePhrases.finish(
      meters: s.distanceM,
      moving: s.movingTime,
      avgPaceSPerKm: s.avgPaceSPerKm,
      run: mode == TravelMode.run,
    ));
    await _checkpoint(done: true);
    return activityId;
  }

  Future<void> discard() async {
    voice.stop();
    engine.finish();
    await _stopStreams();
    final id = activityId;
    if (id != null) await _db.deleteActivity(id);
  }

  void _savePoint(TrackPoint tp) {
    final id = activityId;
    if (id == null) return;
    _db.insertPoint(id,
        t: tp.fix.time,
        lat: tp.fix.lat,
        lon: tp.fix.lon,
        alt: tp.fix.altitude,
        segment: tp.segment);
  }

  Future<void> _checkpoint({bool done = false}) async {
    final id = activityId;
    if (id == null) return;
    final s = engine.snapshot;
    await _db.updateTotals(id,
        distanceM: s.distanceM,
        movingS: s.movingTime.inSeconds,
        elapsedS: s.elapsed.inSeconds,
        progress: s.progress,
        endedAt: done ? (engine.endedAt ?? DateTime.now()) : null,
        done: done);
  }

  Future<void> _stopStreams() async {
    _ticker?.cancel();
    _ticker = null;
    await _gps?.cancel();
    _gps = null;
  }

  LocationSettings _locationSettings() {
    if (defaultTargetPlatform == TargetPlatform.android) {
      // Foreground service: keeps GPS alive with the screen off.
      return AndroidSettings(
        accuracy: LocationAccuracy.best,
        distanceFilter: 0,
        intervalDuration: const Duration(seconds: 1),
        foregroundNotificationConfig: const ForegroundNotificationConfig(
          notificationTitle: 'LoopRun is recording',
          notificationText: 'Your activity is being tracked',
          enableWakeLock: true,
          setOngoing: true,
        ),
      );
    }
    return const LocationSettings(
        accuracy: LocationAccuracy.best, distanceFilter: 0);
  }

  @override
  void dispose() {
    _disposed = true;
    _stopStreams();
    _snaps?.cancel();
    engine.dispose();
    _events.close();
    super.dispose();
  }
}
