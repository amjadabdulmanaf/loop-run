import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../features/run_tracker/engine/geo.dart';
import 'config.dart';
import 'tile_math.dart';
import 'tile_sources.dart';

/// Tile helpers around flutter_map's built-in tile cache:
///  * [probeSources] picks a tile server that answers before the map is shown.
///  * [prefetchRoute] pre-downloads the area around a loop into that same cache
///    (only where the server's policy allows it), so the run map works offline.
class TileCache {
  TileCache._();
  static final TileCache instance = TileCache._();

  final Dio _dio = Dio(BaseOptions(
    responseType: ResponseType.bytes,
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 20),
    // Same User-Agent flutter_map sends for displayed tiles.
    headers: {'User-Agent': 'flutter_map ($userAgentPackageName)'},
  ));

  Future<void> init() async => unawaited(probeSources());

  /// Finds the first tile server that answers.
  Future<void> probeSources() async {
    final sources = TileSources.instance.sources;
    for (var i = 0; i < sources.length; i++) {
      final url = tileUrl(sources[i].urlTemplate, const TileXY(2, 2, 1), subdomains: sources[i].subdomains);
      try {
        final res = await _dio.get<List<int>>(url);
        if (res.data?.isNotEmpty ?? false) {
          debugPrint('[tiles] probe ok: ${sources[i].id}');
          TileSources.instance.select(i, working: true);
          return;
        }
      } on DioException catch (e) {
        final status = e.response?.statusCode;
        debugPrint('[tiles] probe ${sources[i].id} failed: ${status ?? e.type.name} ${e.message ?? ''}');
        if (status != null) TileSources.instance.noteProbeFailure(sources[i].id, 'HTTP $status');
        // Offline / no network: keep the preferred source, the cache covers it.
        if (status == null) return;
      } catch (e) {
        debugPrint('[tiles] probe ${sources[i].id} failed: $e');
      }
    }
    debugPrint('[tiles] no tile server answered');
  }

  /// Downloads tiles around a route (zoom 13-17, one deeper on retina screens)
  /// into flutter_map's cache. Returns how many tiles are available.
  Future<int> prefetchRoute(List<LatLng> route,
      {required bool retina, List<int> zooms = const [13, 14, 15, 16, 17], double paddingM = 250}) async {
    final source = TileSources.instance.current;
    if (route.isEmpty || !source.allowPrefetch) return 0;
    final cache = BuiltInMapCachingProvider.getOrCreateInstance();
    if (!cache.isSupported) return 0;

    final zs = retina ? [for (final z in zooms) z + 1] : zooms;
    final tiles = tilesAroundPath([for (final r in route) GeoPoint(r.latitude, r.longitude)],
        zooms: zs, paddingM: paddingM);
    if (tiles.length > 2000) return 0; // very long route: don't hammer the tile server

    var next = 0, ok = 0;
    Future<void> worker() async {
      while (next < tiles.length) {
        final url = tileUrl(source.urlTemplate, tiles[next++], subdomains: source.subdomains);
        try {
          if (await cache.getTile(url) != null) {
            ok++;
            continue;
          }
          final res = await _dio.get<List<int>>(url);
          final data = res.data;
          if (data == null || data.isEmpty) continue;
          final headers = {for (final e in res.headers.map.entries) e.key.toLowerCase(): e.value.join(',')};
          await cache.putTile(
            url: url,
            metadata: CachedMapTileMetadata.fromHttpHeaders(headers),
            bytes: Uint8List.fromList(data),
          );
          ok++;
        } catch (_) {
          // best effort
        }
      }
    }

    await Future.wait(List.generate(6, (_) => worker()));
    debugPrint('[tiles] pre-downloaded $ok/${tiles.length} tiles for offline use');
    return ok;
  }
}
