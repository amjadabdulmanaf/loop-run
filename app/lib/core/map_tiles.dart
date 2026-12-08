import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';

import 'config.dart';
import 'tile_sources.dart';

/// Turns a light map (OpenStreetMap) into a dark-gray one where every road type
/// (white side streets, orange/yellow main roads) comes out as a lighter gray line
/// on darker land, buildings as dark blocks and water near-black.
/// A negative blue weight lifts the warm-coloured main roads above the land.
/// (A plain inversion would turn white roads black.)
/// Labels stay dark: this is only the fallback when the CARTO dark map is
/// unavailable (CARTO's own labels are light). One filter per tile keeps it fast.
const _a = 1.3; // contrast
const _b = -263.6; // brightness offset (0..255 scale)
const _wr = 0.55 * _a, _wg = 0.8 * _a, _wb = -0.35 * _a;
const ColorFilter _grayRoads = ColorFilter.matrix(<double>[
  _wr, _wg, _wb, 0, _b, //
  _wr, _wg, _wb, 0, _b + 2, //
  _wr, _wg, _wb, 0, _b + 7, // slight cool tint
  0, 0, 0, 1, 0,
]);

Widget grayRoadsTileBuilder(
        BuildContext context, Widget tileWidget, TileImage tile) =>
    ColorFiltered(colorFilter: _grayRoads, child: tileWidget);

/// The one tile layer used by every map in the app.
///
/// Uses flutter_map's standard [NetworkTileProvider], which includes a
/// persistent on-disk tile cache (so viewed areas keep working offline).
/// Tile errors are reported to [TileSources], which falls back to another
/// server if the current one keeps refusing; the layer then rebuilds itself.
/// Retina screens get sharper tiles by loading one zoom level deeper.
class AppTileLayer extends StatefulWidget {
  const AppTileLayer({super.key});

  @override
  State<AppTileLayer> createState() => _AppTileLayerState();
}

class _AppTileLayerState extends State<AppTileLayer> {
  NetworkTileProvider? _provider;
  String? _providerKey;

  @override
  void initState() {
    super.initState();
    TileSources.instance.addListener(_changed);
  }

  @override
  void dispose() {
    TileSources.instance.removeListener(_changed);
    super.dispose(); // the TileLayer disposes its provider itself
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _onTileError(String sourceId, TileImage tile, Object error) {
    final http = error is NetworkImageLoadException ? error : null;
    final reason = http != null
        ? 'HTTP ${http.statusCode} from ${http.uri.host}'
        : 'network error (${error.runtimeType})';
    TileSources.instance.reportFailure(sourceId,
        httpStatus: http?.statusCode, zoom: tile.coordinates.z, reason: reason);
  }

  @override
  Widget build(BuildContext context) {
    final sources = TileSources.instance;
    final s = sources.current;
    final key = '${s.id}#${sources.generation}';
    if (_providerKey != key || _provider == null) {
      // A new TileLayer (new key) disposes the old one together with its provider.
      _provider = NetworkTileProvider(attemptDecodeOfHttpErrorResponses: false);
      _providerKey = key;
    }
    return TileLayer(
      key: ValueKey(key),
      urlTemplate: s.urlTemplate,
      subdomains: s.subdomains,
      retinaMode: RetinaMode.isHighDensity(context),
      userAgentPackageName: userAgentPackageName,
      tileProvider: _provider,
      maxNativeZoom: s.maxNativeZoom,
      evictErrorTileStrategy: EvictErrorTileStrategy.notVisibleRespectMargin,
      errorTileCallback: (tile, error, stackTrace) =>
          _onTileError(s.id, tile, error),
      tileBuilder: s.darken ? grayRoadsTileBuilder : null,
    );
  }
}
