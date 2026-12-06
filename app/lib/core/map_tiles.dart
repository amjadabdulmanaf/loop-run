import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';

import 'config.dart';

/// The one TileLayer used by every map in the app.
/// Retina screens get sharper tiles by loading one zoom level deeper
/// (flutter_map "simulated" retina), so no special @2x tiles are needed.
TileLayer appTileLayer(BuildContext context, TileProvider provider) => TileLayer(
      urlTemplate: tileUrlTemplate,
      subdomains: tileSubdomains,
      retinaMode: RetinaMode.isHighDensity(context),
      userAgentPackageName: userAgentPackageName,
      tileProvider: provider,
      maxNativeZoom: 19,
      tileBuilder: darkenTiles ? darkModeTileBuilder : null,
    );
