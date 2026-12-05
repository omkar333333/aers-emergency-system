import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/config/app_config.dart';
import '../core/location/location_service.dart';
import '../core/maps/osrm_routing_service.dart';
import '../core/maps/overpass_service.dart';
import '../core/theme/app_tokens.dart';
import '../state/auth_provider.dart';
import '../widgets/design_components.dart';

class MapsScreen extends StatefulWidget {
  const MapsScreen({super.key});

  @override
  State<MapsScreen> createState() => _MapsScreenState();
}

class _MapsScreenState extends State<MapsScreen> {
  final MapController _mapController = MapController();
  final LocationService _locationService = LocationService();
  final OverpassService _overpassService = OverpassService();
  final OsrmRoutingService _routingService = OsrmRoutingService();

  LocationCaptureResult? _gpsResult;
  List<dynamic> _nearbyResponders = [];
  List<NearbyFacility> _facilities = [];
  final Set<FacilityType> _activeFilters = {
    FacilityType.hospital,
    FacilityType.clinic,
    FacilityType.police,
    FacilityType.fireStation,
    FacilityType.pharmacy,
  };

  OsrmRouteResult? _activeRoute;
  String? _routeTargetName;
  LatLng? _routeTargetLatLng;
  bool _loadingGps = true;
  bool _loadingFacilities = false;
  bool _loadingRoute = false;
  bool _tileError = false;
  String? _statusBanner;
  String? _routeError;
  double _currentZoom = 14.0;
  final Distance _distanceCalc = const Distance();

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  Future<void> _loadAll() async {
    final api = context.read<AuthProvider>().apiClient;
    setState(() {
      _loadingGps = _gpsResult?.hasFix != true;
      _statusBanner = null;
      _tileError = false;
    });

    // Show OS last-known position immediately if available so map renders without delay
    final immediate = await _locationService.getImmediateLastKnown();
    if (immediate != null && immediate.hasFix && mounted) {
      setState(() {
        _gpsResult = immediate;
        _loadingGps = false;
      });
    }

    final loc = await _locationService.captureRealLocation();
    if (!mounted) return;
    setState(() {
      _gpsResult = loc;
      _loadingGps = false;
      _statusBanner = loc.warningMessage;
    });

    if (!loc.hasFix || loc.latitude == null || loc.longitude == null) {
      return;
    }

    final center = LatLng(loc.latitude!, loc.longitude!);
    try {
      _mapController.move(center, _currentZoom);
    } catch (_) {}

    await Future.wait([
      _fetchNearbyResponders(api, loc.latitude!, loc.longitude!),
      _fetchFacilities(loc.latitude!, loc.longitude!),
    ]);
  }

  Future<void> _fetchNearbyResponders(dynamic api, double lat, double lon) async {
    try {
      final res = await api.request(
        'GET',
        '/responders/nearby?latitude=$lat&longitude=$lon&radius_meters=15000',
      ) as List<dynamic>;
      if (mounted) setState(() => _nearbyResponders = res);
    } catch (e) {
      if (mounted) {
        setState(() => _statusBanner = 'Responder query failed: $e');
      }
    }
  }

  Future<void> _fetchFacilities(double lat, double lon, {bool forceRefresh = false}) async {
    setState(() => _loadingFacilities = true);
    try {
      final res = await _overpassService.fetchNearbyFacilities(
        latitude: lat,
        longitude: lon,
        radiusMeters: 3000,
        forceRefresh: forceRefresh,
      );
      if (mounted) {
        setState(() {
          _facilities = res.facilities;
          _loadingFacilities = false;
          if (res.warning != null && _statusBanner == null) {
            _statusBanner = res.warning;
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loadingFacilities = false;
          _statusBanner = e.toString();
        });
      }
    }
  }

  Future<void> _routeTo(LatLng destination, String name) async {
    if (_gpsResult?.latitude == null || _gpsResult?.longitude == null) return;
    final origin = LatLng(_gpsResult!.latitude!, _gpsResult!.longitude!);
    setState(() {
      _loadingRoute = true;
      _routeTargetName = name;
      _routeTargetLatLng = destination;
      _routeError = null;
    });
    final straightMeters = _distanceCalc.as(LengthUnit.Meter, origin, destination);
    if (straightMeters < 35.0) {
      if (mounted) {
        setState(() {
          _activeRoute = OsrmRouteResult(
            polylinePoints: [origin, destination],
            distanceMeters: straightMeters,
            durationSeconds: 30,
            disclaimer: 'Target is within 35 m of your GPS location.',
          );
          _loadingRoute = false;
        });
        _fitPoints([origin, destination]);
      }
      return;
    }
    try {
      final route = await _routingService.calculateRoute(
        origin: origin,
        destination: destination,
      );
      if (mounted) {
        final pts = route.polylinePoints.length >= 2 ? route.polylinePoints : [origin, destination];
        setState(() {
          _activeRoute = OsrmRouteResult(
            polylinePoints: pts,
            distanceMeters: route.distanceMeters,
            durationSeconds: route.durationSeconds,
            disclaimer: route.disclaimer,
          );
          _loadingRoute = false;
          _routeError = null;
        });
        _fitPoints([origin, destination, ...pts]);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loadingRoute = false;
          _routeError = 'OSRM road route unavailable (~${(straightMeters / 1000).toStringAsFixed(2)} km straight-line): $e';
        });
      }
    }
  }

  void _fitPoints(List<LatLng> pts) {
    if (pts.length < 2) return;
    try {
      final bounds = LatLngBounds.fromPoints(pts);
      _mapController.fitCamera(
        CameraFit.bounds(bounds: bounds, padding: const EdgeInsets.all(52), maxZoom: 17),
      );
    } catch (_) {}
  }

  void _showResponderSheet(Map<String, dynamic> item, LatLng target) {
    final r = item['responder'] as Map<String, dynamic>;
    final distM = (item['distance_meters'] as num?)?.toDouble() ?? 0.0;
    final etaS = (item['eta_seconds'] as num?)?.toInt() ?? 60;
    showModalBottomSheet(
      context: context,
      builder: (_) => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${r['organization'] ?? 'Verified Responder'}', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text('${(r['responder_type'] ?? 'responder').toString().toUpperCase()} • ${(r['availability_status'] ?? 'available').toString().toUpperCase()}'),
            const SizedBox(height: 4),
            Text('Straight-line: ${(distM / 1000).toStringAsFixed(2)} km • Est. ETA ${((etaS / 60).ceil()).clamp(1, 999)} min'),
            const SizedBox(height: 12),
            Row(
              children: [
                FilledButton.icon(
                  icon: const Icon(Icons.directions),
                  label: const Text('Show Route'),
                  onPressed: () {
                    Navigator.pop(context);
                    _routeTo(target, '${r['organization'] ?? 'Responder'}');
                  },
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Close'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Color _facilityColor(FacilityType type) {
    switch (type) {
      case FacilityType.hospital:
        return Colors.red;
      case FacilityType.clinic:
        return Colors.pink;
      case FacilityType.police:
        return Colors.indigo;
      case FacilityType.fireStation:
        return Colors.deepOrange;
      case FacilityType.pharmacy:
        return Colors.teal;
    }
  }

  IconData _facilityIcon(FacilityType type) {
    switch (type) {
      case FacilityType.hospital:
        return Icons.local_hospital;
      case FacilityType.clinic:
        return Icons.medical_services;
      case FacilityType.police:
        return Icons.local_police;
      case FacilityType.fireStation:
        return Icons.local_fire_department;
      case FacilityType.pharmacy:
        return Icons.local_pharmacy;
    }
  }

  void _showFacilitySheet(NearbyFacility facility) {
    showModalBottomSheet(
      context: context,
      builder: (_) => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(facility.name, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(facility.type.label),
            if (facility.address != null) Text('Address: ${facility.address}'),
            if (facility.phone != null) Text('Phone: ${facility.phone}'),
            const SizedBox(height: 12),
            Row(
              children: [
                FilledButton.icon(
                  icon: const Icon(Icons.directions),
                  label: const Text('Show Route'),
                  onPressed: () {
                    Navigator.pop(context);
                    _routeTo(facility.location, facility.name);
                  },
                ),
                const SizedBox(width: 8),
                if (facility.phone != null)
                  OutlinedButton.icon(
                    icon: const Icon(Icons.call),
                    label: const Text('Call'),
                    onPressed: () async {
                      final uri = Uri(scheme: 'tel', path: facility.phone);
                      if (await canLaunchUrl(uri)) await launchUrl(uri);
                    },
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasFix = _gpsResult?.hasFix == true &&
        _gpsResult?.latitude != null &&
        _gpsResult?.longitude != null;
    final userLatLng = hasFix ? LatLng(_gpsResult!.latitude!, _gpsResult!.longitude!) : null;
    final filteredFacilities =
        _facilities.where((f) => _activeFilters.contains(f.type)).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Emergency Map (OpenStreetMap)'),
        actions: [
          if (_loadingFacilities || _loadingRoute)
            const Padding(
              padding: EdgeInsets.all(12),
              child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
            ),
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadAll),
        ],
      ),
      body: Column(
        children: [
          if (_statusBanner != null)
            MaterialBanner(
              content: Text(_statusBanner!, style: const TextStyle(fontSize: 12)),
              actions: [
                if (_gpsResult?.issue == LocationCaptureIssue.gpsDisabled)
                  TextButton(
                    onPressed: () => _locationService.openLocationSettings(),
                    child: const Text('ENABLE GPS'),
                  )
                else if (_gpsResult?.issue == LocationCaptureIssue.permissionDenied ||
                    _gpsResult?.issue == LocationCaptureIssue.permissionPermanentlyDenied)
                  TextButton(
                    onPressed: () => _locationService.openAppSettings(),
                    child: const Text('PERMISSIONS'),
                  ),
                TextButton(onPressed: _loadAll, child: const Text('RETRY')),
              ],
            ),
          if (_tileError)
            Container(
              color: AppTokens.warning.withValues(alpha: 0.14),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(
                children: [
                  const Icon(Icons.wifi_off, size: 16),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text('Map tiles failed to load (offline or server busy).', style: TextStyle(fontSize: 12)),
                  ),
                  TextButton(
                    onPressed: () => setState(() => _tileError = false),
                    child: const Text('RETRY'),
                  ),
                ],
              ),
            ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Row(
              children: FacilityType.values.map((t) {
                final selected = _activeFilters.contains(t);
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: FilterChip(
                    selected: selected,
                    label: Text(t.label),
                    avatar: Icon(_facilityIcon(t), size: 16, color: _facilityColor(t)),
                    onSelected: (v) {
                      setState(() {
                        if (v) {
                          _activeFilters.add(t);
                        } else {
                          _activeFilters.remove(t);
                        }
                      });
                    },
                  ),
                );
              }).toList(),
            ),
          ),
          Expanded(
            child: _loadingGps
                ? const Center(child: CircularProgressIndicator())
                : !hasFix
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.location_off, size: 56, color: Colors.red),
                              const SizedBox(height: 12),
                              Text(
                                _gpsResult?.warningMessage ?? 'GPS location unavailable.',
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 16),
                              FilledButton(onPressed: _loadAll, child: const Text('Retry GPS')),
                            ],
                          ),
                        ),
                      )
                    : Stack(
                        children: [
                          FlutterMap(
                            mapController: _mapController,
                            options: MapOptions(
                              initialCenter: userLatLng!,
                              initialZoom: _currentZoom,
                              onPositionChanged: (pos, _) {
                                _currentZoom = pos.zoom;
                              },
                            ),
                            children: [
                              TileLayer(
                                urlTemplate: AppConfig.osmTileUrlTemplate,
                                userAgentPackageName: AppConfig.osmUserAgentPackageName,
                                tileBuilder: emeraldDarkTileBuilder,
                                errorTileCallback: (tile, error, stackTrace) {
                                  if (mounted && !_tileError) {
                                    setState(() => _tileError = true);
                                  }
                                },
                              ),
                              if (_gpsResult?.accuracyMeters != null)
                                CircleLayer(
                                  circles: [
                                    CircleMarker(
                                      point: userLatLng,
                                      radius: _gpsResult!.accuracyMeters!.clamp(10, 400),
                                      useRadiusInMeter: true,
                                      color: Colors.blue.withValues(alpha: 0.15),
                                      borderColor: Colors.blue,
                                      borderStrokeWidth: 1.5,
                                    ),
                                  ],
                                ),
                              if (_activeRoute != null)
                                PolylineLayer(
                                  polylines: [
                                    Polyline(
                                      points: _activeRoute!.polylinePoints,
                                      color: Theme.of(context).brightness == Brightness.dark
                                          ? AppTokens.accentDark
                                          : AppTokens.accent,
                                      strokeWidth: 5.0,
                                    ),
                                  ],
                                ),
                              MarkerLayer(
                                markers: [
                                  Marker(
                                    point: userLatLng,
                                    width: 40,
                                    height: 40,
                                    child: const Icon(Icons.my_location, color: Colors.blue, size: 32),
                                  ),
                                  ..._nearbyResponders.map((item) {
                                    final r = item['responder'] as Map<String, dynamic>;
                                    final rLat = (r['current_latitude'] as num?)?.toDouble();
                                    final rLon = (r['current_longitude'] as num?)?.toDouble();
                                    if (rLat == null || rLon == null) {
                                      return const Marker(point: LatLng(0, 0), child: SizedBox.shrink());
                                    }
                                    final target = LatLng(rLat, rLon);
                                    return Marker(
                                      point: target,
                                      width: 44,
                                      height: 44,
                                      child: GestureDetector(
                                        onTap: () => _showResponderSheet(item as Map<String, dynamic>, target),
                                        child: const Icon(Icons.local_shipping, color: AppTokens.accentDark, size: 32),
                                      ),
                                    );
                                  }),
                                  ...filteredFacilities.map(
                                    (f) => Marker(
                                      point: f.location,
                                      width: 36,
                                      height: 36,
                                      child: GestureDetector(
                                        onTap: () => _showFacilitySheet(f),
                                        child: Icon(_facilityIcon(f.type), color: _facilityColor(f.type), size: 28),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              RichAttributionWidget(
                                attributions: [
                                  TextSourceAttribution('© OpenStreetMap contributors', onTap: () {}),
                                ],
                              ),
                            ],
                          ),
                          Positioned(
                            right: 12,
                            bottom: 90,
                            child: MapControlCapsule(
                              onZoomIn: () {
                                _currentZoom = (_currentZoom + 1).clamp(3, 19);
                                _mapController.move(_mapController.camera.center, _currentZoom);
                              },
                              onZoomOut: () {
                                _currentZoom = (_currentZoom - 1).clamp(3, 19);
                                _mapController.move(_mapController.camera.center, _currentZoom);
                              },
                              onRecenter: () => _mapController.move(userLatLng, 15),
                            ),
                          ),
                          if (_activeRoute != null || _routeError != null)
                            Positioned(
                              left: 12,
                              right: 12,
                              bottom: 12,
                              child: AppCard(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                borderColor: _routeError != null ? AppTokens.warning : null,
                                child: _routeError != null
                                    ? Row(
                                        children: [
                                          const Icon(Icons.route_outlined, color: AppTokens.warning),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Text(_routeError!, style: const TextStyle(fontSize: 12)),
                                          ),
                                          if (_routeTargetLatLng != null && _routeTargetName != null)
                                            TextButton(
                                              onPressed: () => _routeTo(_routeTargetLatLng!, _routeTargetName!),
                                              child: const Text('RETRY'),
                                            ),
                                          IconButton(
                                            icon: const Icon(Icons.close, size: 18),
                                            onPressed: () => setState(() => _routeError = null),
                                          ),
                                        ],
                                      )
                                    : ListTile(
                                        contentPadding: EdgeInsets.zero,
                                        leading: Icon(Icons.directions, color: Theme.of(context).colorScheme.primary),
                                        title: Text(
                                          'Route to $_routeTargetName: '
                                          '${(_activeRoute!.distanceMeters / 1000).toStringAsFixed(2)} km • '
                                          '${((_activeRoute!.durationSeconds / 60).ceil()).clamp(1, 999)} min',
                                        ),
                                        subtitle: Text(_activeRoute!.disclaimer, style: const TextStyle(fontSize: 11)),
                                        trailing: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            IconButton(
                                              tooltip: 'Fit route on map',
                                              icon: const Icon(Icons.fit_screen_outlined),
                                              onPressed: () => _fitPoints(_activeRoute!.polylinePoints),
                                            ),
                                            IconButton(
                                              icon: const Icon(Icons.close),
                                              onPressed: () => setState(() => _activeRoute = null),
                                            ),
                                          ],
                                        ),
                                      ),
                              ),
                            ),
                        ],
                      ),
          ),
        ],
      ),
    );
  }
}
