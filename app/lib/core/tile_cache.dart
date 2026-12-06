import 'dart:async';
import 'dart:io';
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
import 'tile_sources.dart';

/// Disk cache for map tiles: every tile seen is kept, and (where the tile
/// server allows it) the area around a loop is pre-downloaded before a run,
/// so the map works without signal.
class TileCache {
  TileCache._();
  static final TileCache instance = TileCache._();

  static const int maxBytes = 250 * 1024 * 1024; // pruned to 80% of this at startup

  Directory? _dir;
  final Map<String, Future<Uint8List?>> _inflight = {};
  int _logged = 0;
  final Dio _dio = Dio(BaseOptions(
    responseType: ResponseType.bytes,
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 20),
    headers: {'User-Agent': 'LoopRun/0.1 (Android; $userAgentPackageName)'},
  ));

  Future<void> init() async {
    try {
      final base = await getApplicationSupportDirectory();
      final dir = Directory(p.join(base.path, 'tiles'));
      await dir.create(recursive: true);
      _dir = dir;
      unawaited(_prune());
    } catch (e) {
      debugPrint('[tiles] disk cache disabled: $e');
      _dir = null; // tiles still load from the network
    }
    unawaited(probeSources());
  }

  /// Finds the first tile server that answers, before the map is shown.
  Future<void> probeSources() async {
    final sources = TileSources.instance.sources;
    var sawNetworkError = false;
    for (var i = 0; i < sources.length; i++) {
      final url = tileUrl(sources[i].urlTemplate, const TileXY(2, 2, 1), subdomains: sources[i].subdomains);
      try {
        final res = await _dio.get<List<int>>(url);
        if ((res.data?.isNotEmpty ?? false)) {
          debugPrint('[tiles] probe ok: ${sources[i].id}');
          TileSources.instance.select(i, working: true);
          return;
        }
      } on DioException catch (e) {
        final status = e.response?.statusCode;
        debugPrint('[tiles] probe ${sources[i].id} failed: ${status ?? e.type.name} ${e.message ?? ''}');
        if (status == null) sawNetworkError = true;
      } catch (e) {
        debugPrint('[tiles] probe ${sources[i].id} failed: $e');
      }
      if (sawNetworkError) return; // offline: keep the preferred source, the cache covers it
    }
    TileSources.instance.select(0, working: false);
  }

  File? _file(String url) => _dir == null ? null : File(p.join(_dir!.path, '${tileCacheKey(url)}.png'));

  /// Bytes for a tile: disk first, then network (and saved). Null if unavailable.
  Future<Uint8List?> load(String url, String sourceId) =>
      _inflight[url] ??= _load(url, sourceId).whenComplete(() => _inflight.remove(url));

  Future<Uint8List?> _load(String url, String sourceId) async {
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
      TileSources.instance.reportSuccess(sourceId);
      if (f != null) unawaited(f.writeAsBytes(bytes).then((_) {}, onError: (_) {}));
      return bytes;
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      final host = Uri.tryParse(url)?.host ?? '';
      final reason = status != null ? 'HTTP $status from $host' : 'network error (${e.type.name})';
      if (_logged++ < 5) debugPrint('[tiles] $reason for ${url.split('?').first}');
      TileSources.instance.reportFailure(sourceId, httpStatus: status, reason: reason);
      return null;
    } catch (e) {
      TileSources.instance.reportFailure(sourceId, reason: '$e');
      return null;
    }
  }

  /// Downloads tiles around a route (zoom 13-17, one deeper on retina screens).
  /// Only for servers whose policy allows it. Returns how many are available.
  Future<int> prefetchRoute(List<LatLng> route,
      {required bool retina, List<int> zooms = const [13, 14, 15, 16, 17], double paddingM = 250}) async {
    final source = TileSources.instance.current;
    if (_dir == null || route.isEmpty || !source.allowPrefetch) return 0;
    final zs = retina ? [for (final z in zooms) z + 1] : zooms;
    final tiles = tilesAroundPath([for (final r in route) GeoPoint(r.latitude, r.longitude)],
        zooms: zs, paddingM: paddingM);
    if (tiles.length > 2000) return 0; // very long route: don't hammer the tile server
    var next = 0, ok = 0;
    Future<void> worker() async {
      while (next < tiles.length) {
        final t = tiles[next++];
        final url = tileUrl(source.urlTemplate, t, subdomains: source.subdomains);
        if (await load(url, source.id) != null) ok++;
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
      CachedTileImage(getTileUrl(coordinates, options), TileSources.instance.current.id);
}

@immutable
class CachedTileImage extends ImageProvider<CachedTileImage> {
  const CachedTileImage(this.url, this.sourceId);
  final String url;
  final String sourceId;

  @override
  Future<CachedTileImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<CachedTileImage>(this);

  @override
  ImageStreamCompleter loadImage(CachedTileImage key, ImageDecoderCallback decode) =>
      MultiFrameImageStreamCompleter(codec: _codec(decode), scale: 1.0, debugLabel: url);

  Future<ui.Codec> _codec(ImageDecoderCallback decode) async {
    final bytes = await TileCache.instance.load(url, sourceId);
    if (bytes == null) throw StateError('Tile unavailable: ${url.split('?').first}');
    return decode(await ui.ImmutableBuffer.fromUint8List(bytes));
  }

  @override
  bool operator ==(Object other) => other is CachedTileImage && other.url == url;

  @override
  int get hashCode => url.hashCode;
}
