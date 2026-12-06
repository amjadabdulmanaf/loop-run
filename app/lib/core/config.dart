/// Backend URL. Override at build/run time:
///   flutter run --dart-define=API_BASE_URL=https://looprun-api-8xj6.onrender.com
const String apiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'https://looprun-api-8xj6.onrender.com',
);

/// Map tiles.
///
/// CARTO basemaps now need a (free) key: request one at https://carto.com/basemaps/apikey
/// and pass it at build time:  --dart-define=CARTO_KEY=xxxxxxxx
/// Without a key we fall back to standard OpenStreetMap tiles, darkened on-device.
const String cartoKey = String.fromEnvironment('CARTO_KEY');
const bool hasCartoKey = cartoKey != '';

const String tileUrlTemplate = hasCartoKey
    ? 'https://basemaps.cartocdn.com/rastertiles/dark_all/{z}/{x}/{y}.png?key=$cartoKey'
    : 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
const List<String> tileSubdomains = [];

/// OSM tiles are light; invert them so they match the dark UI.
const bool darkenTiles = !hasCartoKey;

/// OpenStreetMap's tile policy forbids bulk downloading, so we only pre-download
/// the area around a loop when using CARTO.
const bool tilePrefetchAllowed = hasCartoKey;

const String tileAttribution = hasCartoKey
    ? '© OpenStreetMap contributors  © CARTO  · routes: openrouteservice'
    : '© OpenStreetMap contributors  · routes: openrouteservice';
const String userAgentPackageName = 'com.looprun.app';

/// Pace used for the "estimated time" preview (seconds per km).
const int runPaceSPerKm = 360;
const int walkPaceSPerKm = 720;
