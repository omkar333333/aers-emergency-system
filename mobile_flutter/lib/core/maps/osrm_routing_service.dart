import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../config/app_config.dart';

class OsrmRouteResult {
  final List<LatLng> polylinePoints;
  final double distanceMeters;
  final double durationSeconds;
  final String disclaimer;

  const OsrmRouteResult({
    required this.polylinePoints,
    required this.distanceMeters,
    required this.durationSeconds,
    this.disclaimer =
        'Estimated route from public OSRM demo server. Does not reflect live traffic or emergency priority.',
  });
}

/// Calculates driving routes between responder and citizen using a configurable
/// OSRM endpoint (defaults to the public OSRM demo server; zero API key required).
class OsrmRoutingService {
  final http.Client _http;
  final String baseUrl;

  OsrmRoutingService({http.Client? client, String? osrmBaseUrl})
      : _http = client ?? http.Client(),
        baseUrl = (osrmBaseUrl ?? AppConfig.osrmBaseUrl).replaceAll(RegExp(r'/+$'), '');

  Future<OsrmRouteResult> calculateRoute({
    required LatLng origin,
    required LatLng destination,
  }) async {
    final url = Uri.parse(
      '$baseUrl/route/v1/driving/'
      '${origin.longitude},${origin.latitude};'
      '${destination.longitude},${destination.latitude}'
      '?overview=full&geometries=geojson',
    );

    final res = await _http.get(
      url,
      headers: {'User-Agent': '${AppConfig.osmUserAgentPackageName}/1.0'},
    ).timeout(const Duration(seconds: 6));

    if (res.statusCode != 200) {
      throw Exception('OSRM routing returned HTTP ${res.statusCode}');
    }

    return parseOsrmResponse(res.body);
  }

  static OsrmRouteResult parseOsrmResponse(String rawBody) {
    final data = jsonDecode(rawBody) as Map<String, dynamic>;
    if (data['code'] != 'Ok') {
      throw Exception('OSRM routing failed: ${data['message'] ?? data['code']}');
    }
    final routes = data['routes'] as List<dynamic>? ?? [];
    if (routes.isEmpty) {
      throw Exception('No route returned by OSRM');
    }
    final first = routes.first as Map<String, dynamic>;
    final geometry = first['geometry'] as Map<String, dynamic>;
    final coords = geometry['coordinates'] as List<dynamic>;
    final pts = coords.map((pair) {
      final list = pair as List<dynamic>;
      return LatLng((list[1] as num).toDouble(), (list[0] as num).toDouble());
    }).toList();

    return OsrmRouteResult(
      polylinePoints: pts,
      distanceMeters: (first['distance'] as num).toDouble(),
      durationSeconds: (first['duration'] as num).toDouble(),
    );
  }
}
