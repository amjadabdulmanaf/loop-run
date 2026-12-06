import 'package:dio/dio.dart';

import '../features/route_planner/loop_models.dart';
import 'config.dart';

class ApiException implements Exception {
  ApiException(this.message);
  final String message;
  @override
  String toString() => message;
}

class ApiClient {
  ApiClient({String? baseUrl})
      : _dio = Dio(BaseOptions(
          baseUrl: baseUrl ?? apiBaseUrl,
          // Generous: a sleeping Render free instance needs up to ~60 s to wake.
          connectTimeout: const Duration(seconds: 30),
          receiveTimeout: const Duration(seconds: 90),
        ));

  final Dio _dio;

  /// Pings /health so a sleeping server starts waking while the user picks a
  /// distance. Returns true once the server answers.
  Future<bool> warmUp() async {
    try {
      final res = await _dio.get('/health',
          options: Options(receiveTimeout: const Duration(seconds: 90)));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<LoopResponse> generateLoops({
    required double lat,
    required double lon,
    required int distanceM,
    required TravelMode mode,
    int count = 3,
    int variant = 0,
  }) async {
    try {
      final res = await _dio.post('/routes/loop', data: {
        'lat': lat,
        'lon': lon,
        'distance_m': distanceM,
        'mode': mode.name,
        'count': count,
        'variant': variant,
      });
      return LoopResponse.fromJson(res.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiException(_describe(e));
    }
  }

  Future<List<PlaceResult>> geocode(String query, {double? lat, double? lon}) async {
    try {
      final res = await _dio.get('/geocode', queryParameters: {
        'q': query,
        if (lat != null) 'lat': lat,
        if (lon != null) 'lon': lon,
      });
      return (res.data as List)
          .map((e) => PlaceResult.fromJson(e as Map<String, dynamic>))
          .toList();
    } on DioException catch (e) {
      throw ApiException(_describe(e));
    }
  }

  String _describe(DioException e) {
    final data = e.response?.data;
    if (data is Map && data['detail'] != null) {
      final d = data['detail'];
      return d is String ? d : d.toString();
    }
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.connectionError:
        return 'Cannot reach the LoopRun server at ${_dio.options.baseUrl}. '
            'Check your internet connection and try again.';
      case DioExceptionType.receiveTimeout:
        return 'The server took too long to build routes. Try again.';
      default:
        return e.message ?? 'Unknown network error';
    }
  }
}
