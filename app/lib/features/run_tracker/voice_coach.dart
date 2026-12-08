import 'package:flutter_tts/flutter_tts.dart';

/// Thin wrapper around text-to-speech. Never throws; silently does nothing if
/// TTS is unavailable on the device.
class VoiceCoach {
  VoiceCoach({this.enabled = true});

  bool enabled;
  final FlutterTts _tts = FlutterTts();
  bool _ready = false;

  Future<void> init() async {
    try {
      await _tts.setLanguage('en-US');
      await _tts.setSpeechRate(0.5);
      await _tts.setVolume(1.0);
      await _tts.setPitch(1.0);
      await _tts.setQueueMode(
          1); // Android: queue phrases instead of cutting each other off
      _ready = true;
    } catch (_) {
      _ready = false;
    }
  }

  Future<void> say(String text) async {
    if (!enabled || !_ready || text.isEmpty) return;
    try {
      await _tts.speak(text);
    } catch (_) {}
  }

  Future<void> stop() async {
    try {
      await _tts.stop();
    } catch (_) {}
  }
}
