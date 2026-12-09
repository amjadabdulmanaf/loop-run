import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persistent user preferences.
class AppSettings extends ChangeNotifier {
  AppSettings._();
  static final AppSettings instance = AppSettings._();

  SharedPreferences? _prefs;
  bool voice = true;
  bool autoPause = true;

  /// Finish automatically (after a short countdown) when a planned loop is completed.
  bool autoFinish = true;

  /// Last known position, so the map can open there instantly next launch.
  double? lastLat;
  double? lastLon;

  Future<void> load() async {
    try {
      _prefs = await SharedPreferences.getInstance();
      voice = _prefs!.getBool('voice') ?? true;
      autoPause = _prefs!.getBool('autoPause') ?? true;
      autoFinish = _prefs!.getBool('autoFinish') ?? true;
      lastLat = _prefs!.getDouble('lastLat');
      lastLon = _prefs!.getDouble('lastLon');
    } catch (_) {
      // keep defaults
    }
  }

  Future<void> setVoice(bool v) async {
    voice = v;
    notifyListeners();
    await _prefs?.setBool('voice', v);
  }

  Future<void> saveLastLocation(double lat, double lon) async {
    lastLat = lat;
    lastLon = lon;
    await _prefs?.setDouble('lastLat', lat);
    await _prefs?.setDouble('lastLon', lon);
  }

  Future<void> setAutoPause(bool v) async {
    autoPause = v;
    notifyListeners();
    await _prefs?.setBool('autoPause', v);
  }

  Future<void> setAutoFinish(bool v) async {
    autoFinish = v;
    notifyListeners();
    await _prefs?.setBool('autoFinish', v);
  }
}
