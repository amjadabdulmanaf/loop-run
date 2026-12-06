import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persistent user preferences.
class AppSettings extends ChangeNotifier {
  AppSettings._();
  static final AppSettings instance = AppSettings._();

  SharedPreferences? _prefs;
  bool voice = true;
  bool autoPause = true;

  Future<void> load() async {
    try {
      _prefs = await SharedPreferences.getInstance();
      voice = _prefs!.getBool('voice') ?? true;
      autoPause = _prefs!.getBool('autoPause') ?? true;
    } catch (_) {
      // keep defaults
    }
  }

  Future<void> setVoice(bool v) async {
    voice = v;
    notifyListeners();
    await _prefs?.setBool('voice', v);
  }

  Future<void> setAutoPause(bool v) async {
    autoPause = v;
    notifyListeners();
    await _prefs?.setBool('autoPause', v);
  }
}
