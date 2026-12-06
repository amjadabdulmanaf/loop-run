import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';

import 'config.dart';
import 'tile_sources.dart';

/// Turns a light map (OpenStreetMap) into a dark-gray one where every road type
/// (white side streets, orange/yellow main roads) comes out as a lighter gray line
/// on darker land, buildings as dark blocks and water near-black.
/// A negative blue weight lifts the warm-coloured main roads above the land.
/// (A plain inversion would turn white roads black.)
const _a = 1.3; // contrast
const _b = -263.6; // brightness offset (0..255 scale)
const _wr = 0.55 * _a, _wg = 0.8 * _a, _wb = -0.35 * _a;
const ColorFilter _grayRoads = ColorFilter.matrix(<double>[
  _wr, _wg, _wb, 0, _b, //
  _wr, _wg, _wb, 0, _b + 2, //
  _wr, _wg, _wb, 0, _b + 7, // slight cool tint
  0, 0, 0, 1, 0,
]);

Widget grayRoadsTileBuilder(BuildContext context, Widget tileWidget, TileImage tile) =>
    ColorFiltered(colorFilter: _grayRoads, child: tileWidget);

/// The one tile layer used by every map in the app. Rebuilds itself when
/// [TileSources] falls back to another server.
/// Retina screens get sharper tiles by loading one zoom level deeper
/// (flutter_map "simulated" retina), so no special @2x tiles are needed.
Widget appTileLayer(BuildContext context, TileProvider provider) => ListenableBuilder(
      listenable: TileSources.instance,
      builder: (context, _) {
        final s = TileSources.instance.current;
        return TileLayer(
          key: ValueKey(s.id),
          urlTemplate: s.urlTemplate,
          subdomains: s.subdomains,
          retinaMode: RetinaMode.isHighDensity(context),
          userAgentPackageName: userAgentPackageName,
          tileProvider: provider,
          maxNativeZoom: s.maxNativeZoom,
          tileBuilder: s.darken ? grayRoadsTileBuilder : null,
        );
      },
    );
