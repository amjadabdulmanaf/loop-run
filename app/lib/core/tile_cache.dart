import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../features/run_tracker/engine/geo.dart';
import 'config.dart';
import 'tile_math.dart';

/// Disk cache for map tiles: every tile seen is kept, and the area around a
/// loop is pre-downloaded before a run, so the map works without signal.
class TileCache {
  TileCache._();
  static final TileCache instance = TileCache._();

  static const int maxBytes = 250 * 1024 * 1024; // pruned to 80% of this at startup

  Directory? _dir;
  final Map<String, Future<Uint8List?>> _inflight = {};
  final Dio _dio = Dio(BaseOptions(
    responseType: ResponseType.bytes,
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 20),
    headers: {'User-Agent': 'LoopRun/0.1 ($userAgentPackageName)'},
  ));

  Future<void> init() async {
    try {
      final base = await getApplicationSupportDirectory();
      final dir = Directory(p.join(base.path, 'tiles'));
      await dir.create(recursive: true);
      _dir = dir;
      unawaited(_prune());
    } catch (_) {
      _dir = null; // cache disabled, tiles still load from network
    }
  }

  File? _file(String url) => _dir == null ? null : File(p.join(_dir!.path, '${tileCacheKey(url)}.png'));

  /// Bytes for a tile: disk first, then network (and saved). Null if unavailable.
  Future<Uint8List?> load(String url) =>
      _inflight[url] ??= _load(url).whenComplete(() => _inflight.remove(url));

  Future<Uint8List?> _load(String url) async {
    final f = _file(url);
    if (f != null && await f.exists()) {
      try {
        return await f.readAsBytes();
      } catch (_) {}
    }
    try {
      final res = await _dio.get<List<int>>(url);
      final data = res.data;
      if (data == null || data.isEmpty) return null;
      final bytes = Uint8List.fromList(data);
      if (f != null) unawaited(f.writeAsBytes(bytes).then((_) {}, onError: (_) {}));
      return bytes;
    } catch (_) {
      return null;
    }
  }

  /// Downloads tiles around a route (zoom 13-17). Returns how many are available.
  Future<int> prefetchRoute(List<LatLng> route,
      {required bool retina, List<int> zooms = const [13, 14, 15, 16, 17], double paddingM = 250}) async {
    if (_dir == null || route.isEmpty || !tilePrefetchAllowed) return 0;
    // Retina screens display tiles one zoom level deeper (simulated retina).
    final zs = retina ? [for (final z in zooms) z + 1] : zooms;
    final tiles = tilesAroundPath([for (final r in route) GeoPoint(r.latitude, r.longitude)],
        zooms: zs, paddingM: paddingM);
    if (tiles.length > 2000) return 0; // very long route: don't hammer the tile server
    var next = 0, ok = 0;
    Future<void> worker() async {
      while (next < tiles.length) {
        final t = tiles[next++];
        final url = tileUrl(tileUrlTemplate, t, subdomains: tileSubdomains);
        if (await load(url) != null) ok++;
      }
    }

    await Future.wait(List.generate(6, (_) => worker()));
    return ok;
  }

  Future<void> _prune() async {
    final dir = _dir;
    if (dir == null) return;
    final files = <File>[];
    final stats = <String, FileStat>{};
    var total = 0;
    await for (final e in dir.list()) {
      if (e is File) {
        final s = await e.stat();
        stats[e.path] = s;
        total += s.size;
        files.add(e);
      }
    }
    if (total <= maxBytes) return;
    files.sort((a, b) => stats[a.path]!.modified.compareTo(stats[b.path]!.modified));
    for (final f in files) {
      if (total <= maxBytes * 0.8) break;
      total -= stats[f.path]!.size;
      try {
        await f.delete();
      } catch (_) {}
    }
  }
}

/// flutter_map tile provider backed by [TileCache].
/// Keep one instance per screen (not per build) so tiles aren't reloaded.
class CachedTileProvider extends TileProvider {
  CachedTileProvider();

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      CachedTileImage(getTileUrl(coordinates, options));
}

@immutable
class CachedTileImage extends ImageProvider<CachedTileImage> {
  const CachedTileImage(this.url);
  final String url;

  @override
  Future<CachedTileImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<CachedTileImage>(this);

  @override
  ImageStreamCompleter loadImage(CachedTileImage key, ImageDecoderCallback decode) =>
      MultiFrameImageStreamCompleter(codec: _codec(decode), scale: 1.0, debugLabel: url);

  Future<ui.Codec> _codec(ImageDecoderCallback decode) async {
    final bytes = await TileCache.instance.load(url);
    if (bytes == null) throw StateError('Tile unavailable offline: $url');
    return decode(await ui.ImmutableBuffer.fromUint8List(bytes));
  }

  @override
  bool operator ==(Object other) => other is CachedTileImage && other.url == url;

  @override
  int get hashCode => url.hashCode;
}
