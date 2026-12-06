import 'package:flutter_test/flutter_test.dart';
import 'package:looprun/core/tile_math.dart';
import 'package:looprun/features/run_tracker/engine/geo.dart';

void main() {
  test('tile x/y for known points', () {
    expect(lonToTileX(0, 1), 1);
    expect(latToTileY(0, 1), 1);
    // London, zoom 10
    expect(lonToTileX(-0.1278, 10), 511);
    expect(latToTileY(51.5074, 10), 340);
  });

  test('url template + cache key ignores subdomain', () {
    const t = TileXY(17, 93000, 61000);
    final a = tileUrl('https://{s}.example.com/{z}/{x}/{y}{r}.png', t, subdomains: ['a', 'b'], retina: true);
    expect(a, 'https://a.example.com/17/93000/61000@2x.png');
    final b = a.replaceFirst('https://a.', 'https://b.');
    expect(tileCacheKey(a), tileCacheKey(b));
    expect(tileCacheKey(a).contains('/'), isFalse);
    expect(tileCacheKey('https://x.com/1/2/3.png?key=abc'), tileCacheKey('https://x.com/1/2/3.png?key=other'));
  });

  test('tiles around a 3 km loop stay small', () {
    const lat = 12.9716, lon = 77.5946;
    final loop = [
      const GeoPoint(lat, lon),
      const GeoPoint(lat + 0.007, lon),
      const GeoPoint(lat + 0.007, lon + 0.007),
      const GeoPoint(lat, lon + 0.007),
    ];
    final tiles = tilesAroundPath(loop);
    expect(tiles.toSet().length, tiles.length);
    expect(tiles.length, inInclusiveRange(20, 400));
    expect(tiles.where((t) => t.z == 13).length, inInclusiveRange(1, 4));
  });
}
