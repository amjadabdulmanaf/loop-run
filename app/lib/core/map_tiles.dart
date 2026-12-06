import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';

import 'config.dart';
import 'tile_sources.dart';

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
          tileBuilder: s.darken ? darkModeTileBuilder : null,
        );
      },
    );
