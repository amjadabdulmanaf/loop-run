import 'package:flutter/foundation.dart';

import 'config.dart';

/// One raster tile server.
class TileSource {
  const TileSource({
    required this.id,
    required this.urlTemplate,
    required this.attribution,
    this.subdomains = const [],
    this.darken = false,
    this.allowPrefetch = false,
    this.maxNativeZoom = 18, // +1 on retina screens = OSM's deepest level (19)
  });

  final String id;
  final String urlTemplate;
  final List<String> subdomains;

  /// Light tiles get inverted on-device to match the dark UI.
  final bool darken;

  /// Whether the server's policy allows pre-downloading an area for offline use.
  /// (OpenStreetMap's tile policy forbids bulk downloading.)
  final bool allowPrefetch;
  final int maxNativeZoom;
  final String attribution;
}

/// Picks a working tile server and falls back automatically when one keeps
/// failing (bad/missing key, blocked, retired URL...). Listen to it to rebuild maps.
class TileSources extends ChangeNotifier {
  TileSources._() : sources = _build();
  static final TileSources instance = TileSources._();

  final List<TileSource> sources;
  int _index = 0;
  int _failures = 0;
  bool _hadSuccess = false;

  /// Every source failed with an HTTP error.
  bool allFailed = false;

  /// Last error seen for the current source (for the UI / logs).
  String? lastError;

  /// Why the app is not on the preferred (first) source, for Settings.
  String? fallbackReason;

  /// True when the dark CARTO map is unavailable and OSM tiles are darkened on-device.
  bool get usingFallback => current.darken;

  /// Human-readable explanation for Settings.
  String get statusText {
    if (!hasCartoKey) {
      return 'OpenStreetMap (fallback) · this build has no CARTO_KEY';
    }
    if (!usingFallback) return 'CARTO dark map';
    return 'OpenStreetMap (fallback)${fallbackReason != null ? ' · CARTO: $fallbackReason' : ''}';
  }

  TileSource get current => sources[_index];

  /// Bumped when the layer should be rebuilt from scratch (retry, probe result).
  int generation = 0;

  static List<TileSource> _build() => [
        if (hasCartoKey) ...[
          const TileSource(
            id: 'carto',
            urlTemplate:
                'https://basemaps.cartocdn.com/rastertiles/dark_all/{z}/{x}/{y}.png?key=$cartoKey',
            attribution:
                '© OpenStreetMap contributors · © CARTO · Routes: openrouteservice',
            allowPrefetch: true,
            maxNativeZoom:
                19, // +1 on retina screens = CARTO's deepest level (20)
          ),
          const TileSource(
            id: 'carto-legacy',
            urlTemplate:
                'https://basemaps.cartocdn.com/dark_all/{z}/{x}/{y}.png?key=$cartoKey',
            attribution:
                '© OpenStreetMap contributors · © CARTO · Routes: openrouteservice',
            allowPrefetch: true,
            maxNativeZoom:
                19, // +1 on retina screens = CARTO's deepest level (20)
          ),
        ],
        const TileSource(
          id: 'osm',
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          attribution:
              '© OpenStreetMap contributors · Routes: openrouteservice',
          darken: true,
        ),
        const TileSource(
          id: 'osm-hot',
          urlTemplate: 'https://{s}.tile.openstreetmap.fr/hot/{z}/{x}/{y}.png',
          subdomains: ['a', 'b', 'c'],
          attribution:
              '© OpenStreetMap contributors · Tiles: OSM France · Routes: openrouteservice',
          darken: true,
        ),
      ];

  /// Tiles deeper than this never trigger a fallback: a broken key or a blocked
  /// server also fails at low zooms, while close-up zooms can be missing on an
  /// otherwise healthy server.
  static const int failoverMaxZoom = 16;

  /// [httpStatus] == null means a network problem (offline, timeout): we never
  /// switch servers for that, the cache covers it.
  void reportFailure(String sourceId,
      {int? httpStatus, int? zoom, required String reason}) {
    if (sourceId != current.id) return;
    lastError = reason;
    if (httpStatus == null) return;
    if (zoom != null && zoom > failoverMaxZoom) return;
    // A server that already worked this session is only abandoned for auth errors.
    if (_hadSuccess && httpStatus != 401 && httpStatus != 403) return;
    if (++_failures < 3) return;
    if (_index < sources.length - 1) {
      if (!current.darken) fallbackReason = reason;
      _index++;
      _failures = 0;
      _hadSuccess = false;
    } else {
      allFailed = true;
    }
    notifyListeners();
  }

  /// Start over from the preferred source.
  void retry() {
    generation++;
    _index = 0;
    _failures = 0;
    _hadSuccess = false;
    allFailed = false;
    lastError = null;
    fallbackReason = null;
    notifyListeners();
  }

  /// The startup probe found [sourceId] not working.
  void noteProbeFailure(String sourceId, String reason) {
    if (!sources.any((s) => s.id == sourceId && !s.darken)) return;
    fallbackReason ??= reason;
  }

  /// Jump straight to a source (used by the startup probe).
  void select(int index, {required bool working}) {
    if (index != _index) generation++;
    if (!sources[index].darken) fallbackReason = null;
    _index = index;
    _failures = 0;
    _hadSuccess = working;
    allFailed = false;
    notifyListeners();
  }
}
