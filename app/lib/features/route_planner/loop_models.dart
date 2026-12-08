import 'package:latlong2/latlong.dart';

enum TravelMode { run, walk }

class LoopOption {
  LoopOption({
    required this.id,
    required this.seed,
    required this.distanceM,
    required this.targetM,
    required this.ascentM,
    required this.estDurationS,
    required this.overlapRatio,
    required this.points,
  });

  final String id;
  final int seed;
  final double distanceM;
  final int targetM;
  final double ascentM;
  final int estDurationS;
  final double overlapRatio;
  final List<LatLng> points;

  Map<String, dynamic> toJson() => {
        'id': id,
        'seed': seed,
        'distance_m': distanceM,
        'target_m': targetM,
        'ascent_m': ascentM,
        'est_duration_s': estDurationS,
        'overlap_ratio': overlapRatio,
        'points': [
          for (final p in points) [p.latitude, p.longitude]
        ],
      };

  factory LoopOption.fromJson(Map<String, dynamic> j) => LoopOption(
        id: j['id'] as String,
        seed: j['seed'] as int,
        distanceM: (j['distance_m'] as num).toDouble(),
        targetM: j['target_m'] as int,
        ascentM: (j['ascent_m'] as num).toDouble(),
        estDurationS: j['est_duration_s'] as int,
        overlapRatio: (j['overlap_ratio'] as num).toDouble(),
        points: (j['points'] as List)
            .map((p) =>
                LatLng((p[0] as num).toDouble(), (p[1] as num).toDouble()))
            .toList(),
      );
}

class LoopResponse {
  LoopResponse({required this.variant, required this.options});
  final int variant;
  final List<LoopOption> options;

  factory LoopResponse.fromJson(Map<String, dynamic> j) => LoopResponse(
        variant: j['variant'] as int,
        options: (j['options'] as List)
            .map((o) => LoopOption.fromJson(o as Map<String, dynamic>))
            .toList(),
      );
}

class PlaceResult {
  PlaceResult({required this.label, required this.point});
  final String label;
  final LatLng point;

  factory PlaceResult.fromJson(Map<String, dynamic> j) => PlaceResult(
        label: j['label'] as String,
        point:
            LatLng((j['lat'] as num).toDouble(), (j['lon'] as num).toDouble()),
      );
}
