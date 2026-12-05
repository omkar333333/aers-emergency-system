import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/config/app_config.dart';
import '../core/maps/osrm_routing_service.dart';
import '../core/network/ws_service.dart';
import '../core/theme/app_tokens.dart';
import '../models/models.dart';
import '../state/auth_provider.dart';
import '../state/sos_provider.dart';
import '../widgets/design_components.dart';

class TrackingScreen extends StatefulWidget {
  const TrackingScreen({super.key});

  @override
  State<TrackingScreen> createState() => _TrackingScreenState();
}

class _TrackingScreenState extends State<TrackingScreen> {
  final MapController _mapController = MapController();
  final WsService _ws = WsService();
  final OsrmRoutingService _routingService = OsrmRoutingService();
  final Distance _distanceCalc = const Distance();

  WsConnectionState _wsState = WsConnectionState.disconnected;
  String? _incidentId;
  Map<String, dynamic>? _latestIncident;
  List<dynamic> _events = [];
  List<dynamic> _trackPoints = [];
  OsrmRouteResult? _route;
  LatLng? _lastRoutedResponderPos;
  String? _routeError;
  String? _trackingError;
  bool _loadingInitial = true;
  bool _actionBusy = false;
  bool _tileError = false;
  bool _didAutoFit = false;
  double _zoom = 14.0;

  StreamSubscription? _sub;
  StreamSubscription? _stateSub;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _initTracking();
  }

  Future<void> _initTracking() async {
    final sos = context.read<SosProvider>();
    final auth = context.read<AuthProvider>();
    String? incId = sos.activeIncident?.id;

    // Auto-resolve latest active or recent incident if opened directly from dashboard/shortcut
    if (incId == null) {
      try {
        final active = await auth.apiClient.request('GET', '/incidents/active') as List<dynamic>;
        if (active.isNotEmpty) {
          final model = IncidentModel.fromJson(active.first as Map<String, dynamic>);
          sos.setActiveIncident(model);
          incId = model.id;
        } else {
          final recent = await auth.apiClient.request('GET', '/incidents') as List<dynamic>;
          if (recent.isNotEmpty) {
            final model = IncidentModel.fromJson(recent.first as Map<String, dynamic>);
            sos.setActiveIncident(model);
            incId = model.id;
          }
        }
      } catch (e) {
        if (mounted) {
          setState(() {
            _trackingError = 'Could not load active incident: $e';
            _loadingInitial = false;
          });
        }
        return;
      }
    }

    if (incId == null) {
      if (mounted) setState(() => _loadingInitial = false);
      return;
    }

    _incidentId = incId;
    await _refreshFromRest(incId);
    if (mounted) setState(() => _loadingInitial = false);

    final token = await auth.storage.getAccessToken();
    if (token != null && mounted) {
      _ws.connect('/incidents/$incId?token=$token');
      _stateSub = _ws.connectionStates.listen((s) {
        if (mounted) setState(() => _wsState = s);
      });
      _sub = _ws.events.listen((msg) => _handleWsEvent(incId!, msg));
    }

    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      final st = _latestIncident?['status']?.toString();
      if (st == 'resolved' || st == 'cancelled') return;
      if (_incidentId != null) _refreshFromRest(_incidentId!);
    });
  }

  void _handleWsEvent(String incId, Map<String, dynamic> msg) {
    final event = msg['event']?.toString();
    final data = msg['data'];
    if (event == 'responder_location' && data is Map<String, dynamic>) {
      final lat = (data['latitude'] as num?)?.toDouble();
      final lon = (data['longitude'] as num?)?.toDouble();
      if (lat != null && lon != null && mounted) {
        setState(() {
          final existingOrg = _trackPoints.isNotEmpty ? _trackPoints.first['organization'] : null;
          final existingType = _trackPoints.isNotEmpty ? _trackPoints.first['responder_type'] : null;
          _trackPoints = [
            {
              ...data,
              if (existingOrg != null) 'organization': existingOrg,
              if (existingType != null) 'responder_type': existingType,
              'is_stale': false,
            },
            ..._trackPoints,
          ];
        });
        _recalculateRouteIfNeeded();
        return;
      }
    }
    _refreshFromRest(incId);
  }

  Future<void> _refreshFromRest(String incId) async {
    final api = context.read<AuthProvider>().apiClient;
    try {
      final results = await Future.wait([
        api.request('GET', '/incidents/$incId'),
        api.request('GET', '/incidents/$incId/events'),
        api.request('GET', '/responders/incident/$incId/track'),
      ]);
      if (!mounted) return;
      final inc = results[0] as Map<String, dynamic>;
      final ev = results[1] as List<dynamic>;
      final pts = results[2] as List<dynamic>;
      setState(() {
        _latestIncident = inc;
        _events = ev;
        _trackPoints = pts;
        _trackingError = null;
      });
      await _recalculateRouteIfNeeded();
    } catch (e) {
      if (mounted) {
        setState(() => _trackingError = 'Tracking refresh failed: $e');
      }
    }
  }

  Future<void> _recalculateRouteIfNeeded({bool force = false}) async {
    if (_latestIncident == null || _trackPoints.isEmpty) return;
    final incLat = (_latestIncident!['latitude'] as num).toDouble();
    final incLon = (_latestIncident!['longitude'] as num).toDouble();
    final latestResp = _trackPoints.first as Map<String, dynamic>;
    final respLat = (latestResp['latitude'] as num).toDouble();
    final respLon = (latestResp['longitude'] as num).toDouble();

    final respPos = LatLng(respLat, respLon);
    final incPos = LatLng(incLat, incLon);

    if (!force && _lastRoutedResponderPos != null) {
      final movedMeters = _distanceCalc.as(LengthUnit.Meter, _lastRoutedResponderPos!, respPos);
      if (movedMeters < 25.0 && _route != null) return;
    }

    final straightMeters = _distanceCalc.as(LengthUnit.Meter, respPos, incPos);
    if (straightMeters < 35.0) {
      if (mounted) {
        setState(() {
          _route = OsrmRouteResult(
            polylinePoints: [respPos, incPos],
            distanceMeters: straightMeters,
            durationSeconds: 30,
            disclaimer: 'Responder is at incident location (< 35 m).',
          );
          _lastRoutedResponderPos = respPos;
          _routeError = null;
        });
        _fitRouteIfReady(respPos, incPos, [respPos, incPos]);
      }
      return;
    }

    try {
      final route = await _routingService.calculateRoute(origin: respPos, destination: incPos);
      if (!mounted) return;
      final pts = route.polylinePoints.length >= 2 ? route.polylinePoints : [respPos, incPos];
      setState(() {
        _route = OsrmRouteResult(
          polylinePoints: pts,
          distanceMeters: route.distanceMeters,
          durationSeconds: route.durationSeconds,
          disclaimer: route.disclaimer,
        );
        _lastRoutedResponderPos = respPos;
        _routeError = null;
      });
      _fitRouteIfReady(respPos, incPos, pts);
    } catch (e) {
      if (mounted) {
        setState(() {
          _routeError =
              'OSRM road route unavailable (~${(straightMeters / 1000).toStringAsFixed(2)} km straight-line): $e';
        });
        _fitRouteIfReady(respPos, incPos, [respPos, incPos]);
      }
    }
  }

  void _fitRouteIfReady(LatLng respPos, LatLng incPos, List<LatLng> pts, {bool force = false}) {
    if (_didAutoFit && !force) return;
    _didAutoFit = true;
    _fitBounds([respPos, incPos, ...pts]);
  }

  void _fitBounds(List<LatLng> points) {
    if (points.length < 2) return;
    try {
      final bounds = LatLngBounds.fromPoints(points);
      _mapController.fitCamera(
        CameraFit.bounds(bounds: bounds, padding: const EdgeInsets.all(48), maxZoom: 17),
      );
    } catch (_) {}
  }

  bool _isLatestResponderLocationStale() {
    if (_trackPoints.isEmpty) return false;
    final serverStale = _trackPoints.first['is_stale'];
    if (serverStale is bool) return serverStale;
    try {
      final ts = DateTime.parse(_trackPoints.first['recorded_at'] as String).toUtc();
      return DateTime.now().toUtc().difference(ts).inSeconds > AppConfig.staleLocationSeconds;
    } catch (_) {
      return false;
    }
  }

  Future<void> _retryDispatch(String incId) async {
    setState(() => _actionBusy = true);
    try {
      await context.read<AuthProvider>().apiClient.request('POST', '/incidents/$incId/retry-dispatch');
      await _refreshFromRest(incId);
      await _recalculateRouteIfNeeded(force: true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Retry dispatch failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _actionBusy = false);
    }
  }

  Future<void> _cancelIncident(String incId) async {
    setState(() => _actionBusy = true);
    try {
      await context.read<AuthProvider>().apiClient.request('POST', '/incidents/$incId/cancel');
      await _refreshFromRest(incId);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Cancel failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _actionBusy = false);
    }
  }

  Future<void> _dial112() async {
    final uri = Uri(scheme: 'tel', path: AppConfig.indiaEmergencyNumber);
    if (await canLaunchUrl(uri)) await launchUrl(uri);
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _sub?.cancel();
    _stateSub?.cancel();
    _ws.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final activeInc = context.watch<SosProvider>().activeIncident;
    final authUser = context.watch<AuthProvider>().currentUser;
    final incId = _incidentId ?? activeInc?.id;
    final incLat = (_latestIncident?['latitude'] as num?)?.toDouble() ?? activeInc?.latitude;
    final incLon = (_latestIncident?['longitude'] as num?)?.toDouble() ?? activeInc?.longitude;
    final incStatus = _latestIncident?['status']?.toString() ?? activeInc?.status ?? '';
    final respLat = _trackPoints.isNotEmpty ? (_trackPoints.first['latitude'] as num?)?.toDouble() : null;
    final respLon = _trackPoints.isNotEmpty ? (_trackPoints.first['longitude'] as num?)?.toDouble() : null;
    final respOrg = _trackPoints.isNotEmpty ? _trackPoints.first['organization']?.toString() : null;
    final respType = _trackPoints.isNotEmpty ? _trackPoints.first['responder_type']?.toString() : null;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final routeColor = isDark ? AppTokens.accentDark : AppTokens.accent;

    double? straightKm;
    if (incLat != null && incLon != null && respLat != null && respLon != null) {
      straightKm = _distanceCalc.as(
            LengthUnit.Meter,
            LatLng(respLat, respLon),
            LatLng(incLat, incLon),
          ) /
          1000.0;
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Live Responder Tracking'),
        actions: [
          if (incId != null)
            IconButton(
              icon: const Icon(Icons.refresh),
              onPressed: () async {
                await _refreshFromRest(incId);
                await _recalculateRouteIfNeeded(force: true);
              },
            ),
        ],
      ),
      body: _loadingInitial
          ? const Center(child: CircularProgressIndicator())
          : incId == null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.track_changes_outlined, size: 52, color: AppTokens.textSecondary),
                        const SizedBox(height: 12),
                        const Text(
                          'No active SOS incident found.',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Trigger an SOS or open a past incident from History to view live route tracking.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 13, color: AppTokens.textSecondary),
                        ),
                        const SizedBox(height: 16),
                        Wrap(
                          spacing: 10,
                          children: [
                            FilledButton(onPressed: () => context.push('/sos'), child: const Text('Trigger SOS')),
                            OutlinedButton(
                              onPressed: () => context.push('/history'),
                              child: const Text('Incident History'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                )
              : Column(
                  children: [
                    if (_trackingError != null)
                      Container(
                        color: AppTokens.emergency.withValues(alpha: 0.14),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        child: Row(
                          children: [
                            const Icon(Icons.error_outline, size: 16, color: AppTokens.emergency),
                            const SizedBox(width: 8),
                            Expanded(child: Text(_trackingError!, style: const TextStyle(fontSize: 12))),
                            TextButton(
                              onPressed: () => _refreshFromRest(incId),
                              child: const Text('RETRY'),
                            ),
                          ],
                        ),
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
                              child: Text('Map tiles failed to load.', style: TextStyle(fontSize: 12)),
                            ),
                            TextButton(
                              onPressed: () => setState(() => _tileError = false),
                              child: const Text('RETRY'),
                            ),
                          ],
                        ),
                      ),
                    if (incLat != null && incLon != null)
                      SizedBox(
                        height: 290,
                        child: Stack(
                          children: [
                            FlutterMap(
                              mapController: _mapController,
                              options: MapOptions(
                                initialCenter: LatLng(incLat, incLon),
                                initialZoom: _zoom,
                                onPositionChanged: (pos, _) => _zoom = pos.zoom,
                              ),
                              children: [
                                TileLayer(
                                  urlTemplate: AppConfig.osmTileUrlTemplate,
                                  userAgentPackageName: AppConfig.osmUserAgentPackageName,
                                  tileBuilder: emeraldDarkTileBuilder,
                                  errorTileCallback: (_, __, ___) {
                                    if (mounted && !_tileError) setState(() => _tileError = true);
                                  },
                                ),
                                if (_route != null)
                                  PolylineLayer(
                                    polylines: [
                                      Polyline(
                                        points: _route!.polylinePoints,
                                        color: routeColor,
                                        strokeWidth: 5.0,
                                      ),
                                    ],
                                  )
                                else if (respLat != null && respLon != null)
                                  PolylineLayer(
                                    polylines: [
                                      Polyline(
                                        points: [LatLng(respLat, respLon), LatLng(incLat, incLon)],
                                        color: routeColor.withValues(alpha: 0.65),
                                        strokeWidth: 3.5,
                                      ),
                                    ],
                                  ),
                                MarkerLayer(
                                  markers: [
                                    Marker(
                                      point: LatLng(incLat, incLon),
                                      width: 46,
                                      height: 46,
                                      child: Container(
                                        decoration: BoxDecoration(
                                          color: AppTokens.emergency,
                                          shape: BoxShape.circle,
                                          border: Border.all(color: Colors.white, width: 2),
                                        ),
                                        child: const Icon(Icons.sos_rounded, color: Colors.white, size: 22),
                                      ),
                                    ),
                                    if (respLat != null && respLon != null)
                                      Marker(
                                        point: LatLng(respLat, respLon),
                                        width: 46,
                                        height: 46,
                                        child: Container(
                                          decoration: BoxDecoration(
                                            color: AppTokens.accentDark,
                                            shape: BoxShape.circle,
                                            border: Border.all(color: Colors.white, width: 2),
                                          ),
                                          child: const Icon(Icons.local_shipping, color: Colors.white, size: 22),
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
                              right: 10,
                              bottom: 24,
                              child: MapControlCapsule(
                                onZoomIn: () {
                                  _zoom = (_zoom + 1).clamp(3, 19);
                                  _mapController.move(_mapController.camera.center, _zoom);
                                },
                                onZoomOut: () {
                                  _zoom = (_zoom - 1).clamp(3, 19);
                                  _mapController.move(_mapController.camera.center, _zoom);
                                },
                                onRecenter: () {
                                  if (respLat != null && respLon != null) {
                                    _fitBounds([
                                      LatLng(incLat, incLon),
                                      LatLng(respLat, respLon),
                                      if (_route != null) ..._route!.polylinePoints,
                                    ]);
                                  } else {
                                    _mapController.move(LatLng(incLat, incLon), 15);
                                  }
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              StatusPill(
                                label: 'WS: ${_wsState.name}',
                                color: _wsState == WsConnectionState.connected
                                    ? AppTokens.success
                                    : AppTokens.warning,
                              ),
                              if (incStatus.isNotEmpty)
                                StatusPill(
                                  label: incStatus.replaceAll('_', ' '),
                                  color: incStatus == 'resolved'
                                      ? AppTokens.success
                                      : incStatus == 'no_responder'
                                          ? AppTokens.warning
                                          : AppTokens.emergency,
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          if (respLat != null && respLon != null)
                            AppCard(
                              child: Row(
                                children: [
                                  const Icon(Icons.local_shipping_outlined, color: AppTokens.accentDark),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          respOrg ?? 'Assigned Responder',
                                          style: const TextStyle(fontWeight: FontWeight.w600),
                                        ),
                                        Text(
                                          '${(respType ?? 'unit').toUpperCase()}'
                                          '${straightKm != null ? ' • ~${straightKm.toStringAsFixed(2)} km away' : ''}',
                                          style: const TextStyle(fontSize: 12, color: AppTokens.textSecondary),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            )
                          else
                            AppCard(
                              borderColor: AppTokens.warning.withValues(alpha: 0.45),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    incStatus == 'no_responder'
                                        ? 'No verified responder currently nearby.'
                                        : 'Waiting for responder GPS fix...',
                                    style: const TextStyle(fontWeight: FontWeight.w600),
                                  ),
                                  const SizedBox(height: 6),
                                  if (incStatus == 'no_responder' || incStatus == 'reported')
                                    FilledButton.icon(
                                      onPressed: _actionBusy ? null : () => _retryDispatch(incId),
                                      icon: const Icon(Icons.radar),
                                      label: const Text('Retry Find Responder'),
                                    ),
                                ],
                              ),
                            ),
                          if (_isLatestResponderLocationStale()) ...[
                            const SizedBox(height: 8),
                            AppCard(
                              borderColor: AppTokens.warning.withValues(alpha: 0.45),
                              child: const Row(
                                children: [
                                  Icon(Icons.warning_amber_outlined, color: AppTokens.warning),
                                  SizedBox(width: 12),
                                  Expanded(child: Text('Responder GPS is stale (>120s since last update)')),
                                ],
                              ),
                            ),
                          ],
                          if (_route != null) ...[
                            const SizedBox(height: 8),
                            AppCard(
                              borderColor: routeColor.withValues(alpha: 0.45),
                              child: ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: Icon(Icons.directions, color: routeColor),
                                title: Text(
                                  _route!.distanceMeters < 35
                                      ? 'ETA <1 min (${_route!.distanceMeters.toStringAsFixed(0)} m)'
                                      : 'ETA ~${((_route!.durationSeconds / 60).ceil()).clamp(1, 999)} min '
                                          '(${(_route!.distanceMeters / 1000).toStringAsFixed(2)} km)',
                                ),
                                subtitle: Text(_route!.disclaimer, style: const TextStyle(fontSize: 11)),
                                trailing: IconButton(
                                  icon: const Icon(Icons.alt_route),
                                  onPressed: () => _recalculateRouteIfNeeded(force: true),
                                ),
                              ),
                            ),
                          ],
                          if (_routeError != null) ...[
                            const SizedBox(height: 8),
                            AppCard(
                              borderColor: AppTokens.warning.withValues(alpha: 0.45),
                              child: Row(
                                children: [
                                  const Icon(Icons.route_outlined, color: AppTokens.warning),
                                  const SizedBox(width: 10),
                                  Expanded(child: Text(_routeError!, style: const TextStyle(fontSize: 12))),
                                  TextButton(
                                    onPressed: () => _recalculateRouteIfNeeded(force: true),
                                    child: const Text('RETRY'),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              OutlinedButton.icon(
                                icon: const Icon(Icons.call, color: AppTokens.emergency),
                                label: const Text('Call 112 (Manual Fallback)'),
                                onPressed: _dial112,
                              ),
                              if (authUser?.role == 'USER' &&
                                  !['resolved', 'cancelled'].contains(incStatus))
                                OutlinedButton.icon(
                                  icon: const Icon(Icons.cancel_outlined),
                                  label: const Text('Cancel SOS'),
                                  onPressed: _actionBusy ? null : () => _cancelIncident(incId),
                                ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          const Text('Incident Timeline', style: TextStyle(fontWeight: FontWeight.bold)),
                          ..._events.map(
                            (e) => ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: const Icon(Icons.timeline, size: 20),
                              title: Text('${e['event_type']} -> ${e['new_status'] ?? ''}'),
                              subtitle: Text(e['created_at'] as String),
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
