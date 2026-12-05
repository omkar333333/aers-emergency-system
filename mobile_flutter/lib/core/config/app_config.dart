import 'package:shared_preferences/shared_preferences.dart';

class AppConfig {
  static const String _prefApiBaseKey = 'ers_custom_api_base_url';
  static const String _prefApiDefaultKey = 'ers_custom_api_base_default';

  static const String defaultApiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:8000/api/v1',
  );

  static const String defaultWsBaseUrl = String.fromEnvironment(
    'WS_BASE_URL',
    defaultValue: 'ws://10.0.2.2:8000/api/v1/ws',
  );

  static String _runtimeApiBaseUrl = defaultApiBaseUrl;

  static String get apiBaseUrl => _runtimeApiBaseUrl;

  static String get wsBaseUrl {
    final uri = Uri.parse(_runtimeApiBaseUrl);
    final wsScheme = uri.scheme == 'https' ? 'wss' : 'ws';
    final path = uri.path.replaceAll(RegExp(r'/+$'), '');
    return '$wsScheme://${uri.authority}$path/ws';
  }

  static Future<void> loadRuntimeConfig() async {
    final prefs = await SharedPreferences.getInstance();
    final prevDefault = prefs.getString(_prefApiDefaultKey);
    // Whenever a newly installed APK ships a new compile-time default URL (or upgrades from an older build),
    // discard stale saved overrides from previous installs.
    if (prevDefault != defaultApiBaseUrl) {
      await prefs.remove(_prefApiBaseKey);
      await prefs.setString(_prefApiDefaultKey, defaultApiBaseUrl);
      _runtimeApiBaseUrl = defaultApiBaseUrl;
      return;
    }
    await prefs.setString(_prefApiDefaultKey, defaultApiBaseUrl);
    final saved = prefs.getString(_prefApiBaseKey);
    if (saved != null && saved.trim().isNotEmpty) {
      _runtimeApiBaseUrl = saved.trim().replaceAll(RegExp(r'/+$'), '');
    }
  }

  static Future<void> setRuntimeApiBaseUrl(String url) async {
    final normalized = url.trim().replaceAll(RegExp(r'/+$'), '');
    _runtimeApiBaseUrl = normalized.isEmpty ? defaultApiBaseUrl : normalized;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefApiDefaultKey, defaultApiBaseUrl);
    if (normalized.isEmpty || _runtimeApiBaseUrl == defaultApiBaseUrl) {
      await prefs.remove(_prefApiBaseKey);
    } else {
      await prefs.setString(_prefApiBaseKey, _runtimeApiBaseUrl);
    }
  }

  static Future<void> resetToDefaultApiBaseUrl() async {
    _runtimeApiBaseUrl = defaultApiBaseUrl;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefApiBaseKey);
    await prefs.setString(_prefApiDefaultKey, defaultApiBaseUrl);
  }

  static const String osmTileUrlTemplate = String.fromEnvironment(
    'OSM_TILE_URL',
    defaultValue: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
  );

  static const String osmUserAgentPackageName =
      'com.aers.emergency.emergency_response_app';

  static const String overpassApiUrl = String.fromEnvironment(
    'OVERPASS_API_URL',
    defaultValue: 'https://overpass-api.de/api/interpreter',
  );

  static const String osrmBaseUrl = String.fromEnvironment(
    'OSRM_BASE_URL',
    defaultValue: 'https://router.project-osrm.org',
  );

  static const bool demoModeDefault = bool.fromEnvironment(
    'DEMO_MODE',
    defaultValue: true,
  );

  static const String indiaEmergencyNumber = '112';
  static const double maxAcceptableGpsAccuracyMeters = 150.0;
  static const int staleLocationSeconds = 120;

  static const String academicDisclaimer =
      'Academic Major Project Prototype — NOT an official emergency dispatch network. '
      'In a real emergency in India, dial 112 immediately.';

  static String get serverOrigin {
    final uri = Uri.parse(apiBaseUrl);
    return '${uri.scheme}://${uri.authority}';
  }

  static String? resolveMediaUrl(String? pathOrUrl) {
    if (pathOrUrl == null || pathOrUrl.isEmpty) return null;
    if (pathOrUrl.startsWith('http://') || pathOrUrl.startsWith('https://')) {
      return pathOrUrl;
    }
    return '$serverOrigin$pathOrUrl';
  }
}
