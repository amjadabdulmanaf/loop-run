/// Backend URL. Override at build/run time:
///   flutter run --dart-define=API_BASE_URL=https://looprun-api.onrender.com
/// Default 10.0.2.2 = local Docker backend as seen from the Android emulator.
const String apiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'http://10.0.2.2:8080',
);

/// Dark basemap (CARTO "dark matter", OpenStreetMap data). Free for personal /
/// low-volume use with attribution. `{r}` becomes @2x on high-density screens.
const String tileUrlTemplate = 'https://{s}.basemaps.cartocdn.com/dark_all/{z}/{x}/{y}{r}.png';
const List<String> tileSubdomains = ['a', 'b', 'c', 'd'];
const String tileAttribution = '© OpenStreetMap contributors  © CARTO  · routes: openrouteservice';
const String userAgentPackageName = 'com.looprun.app';

/// Pace used for the "estimated time" preview (seconds per km).
const int runPaceSPerKm = 360;
const int walkPaceSPerKm = 720;
