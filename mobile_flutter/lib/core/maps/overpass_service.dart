import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/app_config.dart';

enum FacilityType {
  hospital,
  clinic,
  police,
  fireStation,
  pharmacy,
}

extension FacilityTypeX on FacilityType {
  String get osmTag {
    switch (this) {
      case FacilityType.hospital:
        return 'hospital';
      case FacilityType.clinic:
        return 'clinic';
      case FacilityType.police:
        return 'police';
      case FacilityType.fireStation:
        return 'fire_station';
      case FacilityType.pharmacy:
        return 'pharmacy';
    }
  }

  String get label {
    switch (this) {
      case FacilityType.hospital:
        return 'Hospital';
      case FacilityType.clinic:
        return 'Clinic';
      case FacilityType.police:
        return 'Police Station';
      case FacilityType.fireStation:
        return 'Fire Station';
      case FacilityType.pharmacy:
        return 'Pharmacy';
    }
  }

  static FacilityType fromOsmTag(String? tag) {
    return FacilityType.values.firstWhere(
      (e) => e.osmTag == tag,
      orElse: () => FacilityType.clinic,
    );
  }
}

class NearbyFacility {
  final String id;
  final String name;
  final FacilityType type;
  final LatLng location;
  final String? phone;
  final String? address;

  NearbyFacility({
    required this.id,
    required this.name,
    required this.type,
    required this.location,
    this.phone,
    this.address,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'type': type.osmTag,
        'lat': location.latitude,
        'lon': location.longitude,
        'phone': phone,
        'address': address,
      };

  factory NearbyFacility.fromJson(Map<String, dynamic> json) {
    return NearbyFacility(
      id: json['id'] as String,
      name: json['name'] as String,
      type: FacilityTypeX.fromOsmTag(json['type'] as String?),
      location: LatLng(
        (json['lat'] as num).toDouble(),
        (json['lon'] as num).toDouble(),
      ),
      phone: json['phone'] as String?,
      address: json['address'] as String?,
    );
  }
}

class OverpassResult {
  final List<NearbyFacility> facilities;
  final bool fromCache;
  final String? warning;

  OverpassResult({
    required this.facilities,
    required this.fromCache,
    this.warning,
  });
}

/// Queries the public OpenStreetMap Overpass API with caching, rate-limiting,
/// timeout, and exponential-backoff retries. Never requires any API key.
class OverpassService {
  static const Duration _cacheTtl = Duration(minutes: 5);
  static const Duration _minCooldown = Duration(seconds: 4);
  static final Map<String, ({DateTime fetchedAt, List<NearbyFacility> items})>
      _memoryCache = {};
  static DateTime? _lastNetworkCall;

  final http.Client _http;

  OverpassService({http.Client? client}) : _http = client ?? http.Client();

  static String gridCacheKey(double lat, double lon, int radiusMeters) {
    // ~500m grid quantization prevents redundant Overpass queries on minor GPS jitter
    final qLat = (lat * 200).round();
    final qLon = (lon * 200).round();
    return 'overpass_${qLat}_${qLon}_$radiusMeters';
  }

  Future<OverpassResult> fetchNearbyFacilities({
    required double latitude,
    required double longitude,
    int radiusMeters = 3000,
    bool forceRefresh = false,
  }) async {
    final key = gridCacheKey(latitude, longitude, radiusMeters);
    final now = DateTime.now().toUtc();

    // 1. Check in-memory cache
    if (!forceRefresh && _memoryCache.containsKey(key)) {
      final cached = _memoryCache[key]!;
      if (now.difference(cached.fetchedAt) < _cacheTtl) {
        return OverpassResult(
          facilities: cached.items,
          fromCache: true,
          warning: 'Showing cached OpenStreetMap facilities (coverage varies by area).',
        );
      }
    }

    // 2. Check SharedPreferences cache
    if (!forceRefresh) {
      final diskCached = await _loadDiskCache(key, now);
      if (diskCached != null) {
        _memoryCache[key] = (fetchedAt: now, items: diskCached);
        return OverpassResult(
          facilities: diskCached,
          fromCache: true,
          warning: 'Showing locally cached OpenStreetMap facilities.',
        );
      }
    }

    // 3. Enforce polite rate limit against public Overpass servers
    if (_lastNetworkCall != null && now.difference(_lastNetworkCall!) < _minCooldown) {
      final staleDisk = await _loadDiskCache(key, now, ignoreTtl: true);
      if (staleDisk != null) {
        return OverpassResult(
          facilities: staleDisk,
          fromCache: true,
          warning: 'Rate-limited Overpass requests to protect public server; using cached facilities.',
        );
      }
    }

    final query = '''
[out:json][timeout:7];
(
  node["amenity"~"^(hospital|clinic|police|fire_station|pharmacy)\$"](around:$radiusMeters,$latitude,$longitude);
  way["amenity"~"^(hospital|clinic|police|fire_station|pharmacy)\$"](around:$radiusMeters,$latitude,$longitude);
);
out center 60;
''';

    Exception? lastErr;
    for (int attempt = 0; attempt < 2; attempt++) {
      try {
        _lastNetworkCall = DateTime.now().toUtc();
        final res = await _http
            .post(
              Uri.parse(AppConfig.overpassApiUrl),
              headers: {
                'Content-Type': 'application/x-www-form-urlencoded',
                'User-Agent': '${AppConfig.osmUserAgentPackageName}/1.0',
              },
              body: {'data': query},
            )
            .timeout(const Duration(seconds: 8));

        if (res.statusCode == 200) {
          final parsed = parseOverpassJson(res.body);
          _memoryCache[key] = (fetchedAt: DateTime.now().toUtc(), items: parsed);
          await _saveDiskCache(key, parsed);
          return OverpassResult(
            facilities: parsed,
            fromCache: false,
            warning: parsed.isEmpty
                ? 'No mapped OSM facilities returned nearby. Missing facilities may simply be unmapped in OpenStreetMap.'
                : 'OpenStreetMap community data — missing facilities do not mean none exist.',
          );
        }

        if (res.statusCode == 429 || res.statusCode == 503 || res.statusCode == 504) {
          lastErr = Exception('Overpass busy (${res.statusCode})');
          await Future<void>.delayed(Duration(seconds: pow(2, attempt + 1).toInt()));
          continue;
        }
        throw Exception('Overpass HTTP ${res.statusCode}');
      } on TimeoutException catch (e) {
        lastErr = e;
        await Future<void>.delayed(Duration(seconds: pow(2, attempt + 1).toInt()));
      } catch (e) {
        lastErr = e is Exception ? e : Exception(e.toString());
        break;
      }
    }

    final fallbackDisk = await _loadDiskCache(key, now, ignoreTtl: true);
    if (fallbackDisk != null) {
      return OverpassResult(
        facilities: fallbackDisk,
        fromCache: true,
        warning: 'Overpass unreachable ($lastErr). Showing previously cached facilities.',
      );
    }
    throw Exception('Unable to load nearby facilities from OpenStreetMap Overpass: $lastErr');
  }

  static List<NearbyFacility> parseOverpassJson(String rawBody) {
    final decoded = jsonDecode(rawBody) as Map<String, dynamic>;
    final elements = decoded['elements'] as List<dynamic>? ?? [];
    final out = <NearbyFacility>[];
    for (final el in elements) {
      final map = el as Map<String, dynamic>;
      final tags = map['tags'] as Map<String, dynamic>? ?? {};
      final amenity = tags['amenity'] as String?;
      if (amenity == null) continue;

      double? lat = (map['lat'] as num?)?.toDouble();
      double? lon = (map['lon'] as num?)?.toDouble();
      if (lat == null || lon == null) {
        final center = map['center'] as Map<String, dynamic>?;
        lat = (center?['lat'] as num?)?.toDouble();
        lon = (center?['lon'] as num?)?.toDouble();
      }
      if (lat == null || lon == null) continue;

      final type = FacilityTypeX.fromOsmTag(amenity);
      final name = (tags['name'] as String?)?.trim();
      out.add(
        NearbyFacility(
          id: '${map['type']}_${map['id']}',
          name: (name != null && name.isNotEmpty) ? name : type.label,
          type: type,
          location: LatLng(lat, lon),
          phone: (tags['phone'] ?? tags['contact:phone']) as String?,
          address: (tags['addr:full'] ?? tags['addr:street']) as String?,
        ),
      );
    }
    return out;
  }

  Future<List<NearbyFacility>?> _loadDiskCache(
    String key,
    DateTime now, {
    bool ignoreTtl = false,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(key);
      if (raw == null) return null;
      final obj = jsonDecode(raw) as Map<String, dynamic>;
      final ts = DateTime.parse(obj['ts'] as String);
      if (!ignoreTtl && now.difference(ts) >= _cacheTtl) return null;
      final list = obj['items'] as List<dynamic>;
      return list
          .map((e) => NearbyFacility.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return null;
    }
  }

  Future<void> _saveDiskCache(String key, List<NearbyFacility> items) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        key,
        jsonEncode({
          'ts': DateTime.now().toUtc().toIso8601String(),
          'items': items.map((e) => e.toJson()).toList(),
        }),
      );
    } catch (_) {}
  }
}
