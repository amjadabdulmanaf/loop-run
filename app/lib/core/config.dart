/// Backend URL. Override at build/run time:
///   flutter run --dart-define=API_BASE_URL=https://looprun-api-8xj6.onrender.com
const String apiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'http://localhost:8080',
);

/// Public privacy policy (served by the backend; also linked from the Play listing).
const String privacyPolicyUrl = '$apiBaseUrl/privacy';

/// Map tiles: see core/tile_sources.dart for the source list and fallbacks.
///
/// CARTO's dark basemap needs a free key (https://carto.com/basemaps/apikey):
///   --dart-define=CARTO_KEY=xxxxxxxx
/// Without it (or if CARTO fails) the app uses OpenStreetMap tiles, darkened on-device.
const String cartoKey = String.fromEnvironment('CARTO_KEY');
const bool hasCartoKey = cartoKey != '';

/// Sent to tile servers in the User-Agent (must match the real Android applicationId).
const String userAgentPackageName = 'com.amjad.looprun';

/// Pace used for the "estimated time" preview (seconds per km).
const int runPaceSPerKm = 360;
const int walkPaceSPerKm = 720;
