import 'dart:math' as math;

import '../features/run_tracker/engine/geo.dart';

/// Slippy-map tile helpers (pure Dart, unit-tested).
class TileXY {
  const TileXY(this.z, this.x, this.y);
  final int z;
  final int x;
  final int y;

  @override
  bool operator ==(Object other) => other is TileXY && other.z == z && other.x == x && other.y == y;
  @override
  int get hashCode => Object.hash(z, x, y);
  @override
  String toString() => '$z/$x/$y';
}

int lonToTileX(double lon, int z) {
  final n = 1 << z;
  return ((lon + 180) / 360 * n).floor().clamp(0, n - 1).toInt();
}

int latToTileY(double lat, int z) {
  final n = 1 << z;
  final r = lat * math.pi / 180;
  final y = (1 - math.log(math.tan(r) + 1 / math.cos(r)) / math.pi) / 2 * n;
  return y.floor().clamp(0, n - 1).toInt();
}

/// All tiles covering the path's bounding box (+ padding) at the given zooms.
List<TileXY> tilesAroundPath(List<GeoPoint> path,
    {List<int> zooms = const [13, 14, 15, 16, 17], double paddingM = 250}) {
  if (path.isEmpty) return const [];
  var minLat = path.first.lat, maxLat = path.first.lat;
  var minLon = path.first.lon, maxLon = path.first.lon;
  for (final p in path) {
    minLat = math.min(minLat, p.lat);
    maxLat = math.max(maxLat, p.lat);
    minLon = math.min(minLon, p.lon);
    maxLon = math.max(maxLon, p.lon);
  }
  final dLat = paddingM / 111195.0;
  final dLon = paddingM / (111195.0 * math.cos((minLat + maxLat) / 2 * math.pi / 180));
  minLat -= dLat;
  maxLat += dLat;
  minLon -= dLon;
  maxLon += dLon;

  final out = <TileXY>[];
  for (final z in zooms) {
    final x0 = lonToTileX(minLon, z), x1 = lonToTileX(maxLon, z);
    final y0 = latToTileY(maxLat, z), y1 = latToTileY(minLat, z); // north = smaller y
    for (var x = x0; x <= x1; x++) {
      for (var y = y0; y <= y1; y++) {
        out.add(TileXY(z, x, y));
      }
    }
  }
  return out;
}

String tileUrl(String template, TileXY t, {required List<String> subdomains, bool retina = false}) => template
    .replaceAll('{s}', subdomains.isEmpty ? '' : subdomains[(t.x + t.y) % subdomains.length])
    .replaceAll('{z}', '${t.z}')
    .replaceAll('{x}', '${t.x}')
    .replaceAll('{y}', '${t.y}')
    .replaceAll('{r}', retina ? '@2x' : '');

/// File-safe cache key; the subdomain is dropped so a/b/c/d share one entry.
String tileCacheKey(String url) {
  final noQuery = url.split('?').first; // drop ?key=... so a new API key keeps the cache
  final noScheme = noQuery.replaceFirst(RegExp(r'^https?://'), '');
  final noSubdomain = noScheme.replaceFirst(RegExp(r'^[a-z]\.'), ''); // a./b./c. mirrors share one entry
  return noSubdomain.replaceAll(RegExp(r'[^A-Za-z0-9@]'), '_');
}
