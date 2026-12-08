import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';

import 'config.dart';
import 'tile_sources.dart';

/// Fallback look for light OpenStreetMap tiles, drawn in two layers:
///
/// 1. [_grayRoads] turns the map dark gray: every road type (white side streets,
///    orange/yellow main roads) becomes a lighter gray line on darker land.
///    A negative blue weight lifts the warm-coloured main roads above the land.
///    (A plain inversion would turn white roads darker than the land.)
/// 2. [_lightLabels] repaints only the dark pixels (street names, place names,
///    icons) in light gray, with transparency everywhere else. Without it the
///    black OSM labels would stay black on the dark map.
const _a = 1.3; // contrast
const _b = -263.6; // brightness offset (0..255 scale)
const _wr = 0.55 * _a, _wg = 0.8 * _a, _wb = -0.35 * _a;
const ColorFilter _grayRoads = ColorFilter.matrix(<double>[
  _wr, _wg, _wb, 0, _b, //
  _wr, _wg, _wb, 0, _b + 2, //
  _wr, _wg, _wb, 0, _b + 7, // slight cool tint
  0, 0, 0, 1, 0,
]);

// Label layer: opacity = k * (threshold - luminance), colour = light gray (#ACB2BA,
// close to the CARTO dark labels). Pixels lighter than the threshold vanish.
const _labelThreshold = 165.0; // 0..255 luminance; text, icons, outlines are darker
const _labelGain = 3.0; // how fast labels become opaque below the threshold
const ColorFilter _lightLabels = ColorFilter.matrix(<double>[
  0, 0, 0, 0, 172, //
  0, 0, 0, 0, 178, //
  0, 0, 0, 0, 186, //
  -_labelGain * 0.299, -_labelGain * 0.587, -_labelGain * 0.114, 0, _labelGain * _labelThreshold,
]);

Widget darkFallbackTileBuilder(BuildContext context, Widget tileWidget, TileImage tile) => Stack(
      fit: StackFit.expand,
      children: [
        ColorFiltered(colorFilter: _grayRoads, child: tileWidget),
        ColorFiltered(colorFilter: _lightLabels, child: tileWidget),
      ],
    );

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
  int _logged = 0;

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

  void _onTileError(String sourceId, Object error) {
    final http = error is NetworkImageLoadException ? error : null;
    final reason = http != null
        ? 'HTTP ${http.statusCode} from ${http.uri.host}'
        : 'network error (${error.runtimeType})';
    if (_logged++ < 5) debugPrint('[tiles] $sourceId tile failed: $error');
    TileSources.instance.reportFailure(sourceId, httpStatus: http?.statusCode, reason: reason);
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
      errorTileCallback: (tile, error, stackTrace) => _onTileError(s.id, error),
      tileBuilder: s.darken ? darkFallbackTileBuilder : null,
    );
  }
}
