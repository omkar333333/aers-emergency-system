import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/location/location_service.dart';
import '../core/network/ws_service.dart';
import '../core/theme/app_tokens.dart';
import '../models/models.dart';
import '../state/auth_provider.dart';
import '../state/sos_provider.dart';
import '../widgets/design_components.dart';

class ResponderDashboardScreen extends StatefulWidget {
  const ResponderDashboardScreen({super.key});

  @override
  State<ResponderDashboardScreen> createState() => _ResponderDashboardScreenState();
}

class _ResponderDashboardScreenState extends State<ResponderDashboardScreen> {
  final LocationService _locationService = LocationService();
  final WsService _ws = WsService();

  Map<String, dynamic>? _profile;
  List<DispatchOfferModel> _dispatches = [];
  String? _statusMsg;
  DateTime? _lastGpsSentAt;
  WsConnectionState _wsState = WsConnectionState.disconnected;

  StreamSubscription<Position>? _posSub;
  StreamSubscription? _wsSub;
  StreamSubscription? _wsStateSub;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _initConsole();
  }

  Future<void> _initConsole() async {
    await _refresh();
    if (!mounted) return;
    final token = await context.read<AuthProvider>().storage.getAccessToken();
    if (token != null && mounted) {
      _ws.connect('/responder?token=$token');
      _wsStateSub = _ws.connectionStates.listen((s) {
        if (mounted) setState(() => _wsState = s);
      });
      _wsSub = _ws.events.listen((_) => _refresh());
    }
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 6), (_) => _refresh());
  }

  Future<void> _refresh() async {
    final api = context.read<AuthProvider>().apiClient;
    try {
      final results = await Future.wait([
        api.request('GET', '/responders/me'),
        api.request('GET', '/dispatch/me'),
      ]);
      if (!mounted) return;
      final p = results[0] as Map<String, dynamic>;
      final d = results[1] as List<dynamic>;
      setState(() {
        _profile = p;
        _dispatches = d.map((e) => DispatchOfferModel.fromJson(e as Map<String, dynamic>)).toList();
        _statusMsg = null;
      });
      _syncLocationStream();
    } catch (e) {
      if (mounted) setState(() => _statusMsg = e.toString());
    }
  }

  String? get _activeAcceptedIncidentId {
    return _dispatches
        .where((d) =>
            d.status == 'accepted' &&
            d.incidentStatus != 'resolved' &&
            d.incidentStatus != 'cancelled')
        .map((d) => d.incidentId)
        .firstOrNull;
  }

  void _syncLocationStream() {
    final verified = _profile?['verification_status'] == 'verified';
    final avail = _profile?['availability_status']?.toString() ?? 'offline';
    final shouldStream = verified && (avail == 'available' || avail == 'busy');
    if (shouldStream && _posSub == null) {
      final api = context.read<AuthProvider>().apiClient;
      _posSub = _locationService.watchPositionStream(distanceFilterMeters: 15).listen((pos) {
        api.request('POST', '/responders/me/location', body: {
          'latitude': pos.latitude,
          'longitude': pos.longitude,
          'accuracy_meters': pos.accuracy,
          'speed_mps': pos.speed < 0 ? 0.0 : pos.speed,
          'heading_deg': pos.heading < 0 ? 0.0 : pos.heading,
          'incident_id': _activeAcceptedIncidentId,
        }).then((_) {
          if (mounted) setState(() => _lastGpsSentAt = DateTime.now());
        }).catchError((_) {});
      });
    } else if (!shouldStream && _posSub != null) {
      _posSub?.cancel();
      _posSub = null;
    }
  }

  Future<void> _setAvailability(String status) async {
    final api = context.read<AuthProvider>().apiClient;
    try {
      await api.request('PATCH', '/responders/me/availability', body: {'availability_status': status});
      if (status == 'available') {
        await _sendLocationUpdate(_activeAcceptedIncidentId);
      } else {
        await _posSub?.cancel();
        _posSub = null;
      }
      await _refresh();
    } catch (e) {
      if (mounted) setState(() => _statusMsg = e.toString());
    }
  }

  Future<void> _sendLocationUpdate(String? incidentId) async {
    final api = context.read<AuthProvider>().apiClient;
    final loc = await _locationService.captureRealLocation();
    if (!loc.hasFix || loc.latitude == null || loc.longitude == null) {
      if (mounted) {
        setState(() => _statusMsg = loc.warningMessage ?? 'GPS fix unavailable.');
      }
      return;
    }
    try {
      await api.request('POST', '/responders/me/location', body: {
        'latitude': loc.latitude,
        'longitude': loc.longitude,
        'accuracy_meters': loc.accuracyMeters ?? 10.0,
        'incident_id': incidentId,
      });
      if (mounted) {
        setState(() {
          _lastGpsSentAt = DateTime.now();
          _statusMsg = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _statusMsg = 'Location push failed: $e');
    }
  }

  Future<void> _accept(DispatchOfferModel offer) async {
    final api = context.read<AuthProvider>().apiClient;
    try {
      await api.request('POST', '/dispatch/${offer.id}/accept');
      await _sendLocationUpdate(offer.incidentId);
      await _refresh();
    } catch (e) {
      if (mounted) setState(() => _statusMsg = e.toString());
    }
  }

  Future<void> _reject(DispatchOfferModel offer) async {
    final api = context.read<AuthProvider>().apiClient;
    try {
      await api.request('POST', '/dispatch/${offer.id}/reject', body: {'reason': 'Responder unavailable'});
      await _refresh();
    } catch (e) {
      if (mounted) setState(() => _statusMsg = e.toString());
    }
  }

  Future<void> _updateIncidentStatus(String incidentId, String nextStatus) async {
    final api = context.read<AuthProvider>().apiClient;
    try {
      await api.request('PATCH', '/incidents/$incidentId/status', body: {'status': nextStatus});
      await _refresh();
    } catch (e) {
      if (mounted) setState(() => _statusMsg = e.toString());
    }
  }

  Future<void> _openNavigationMap(DispatchOfferModel d) async {
    final auth = context.read<AuthProvider>();
    final sos = context.read<SosProvider>();
    try {
      final json = await auth.apiClient.request('GET', '/incidents/${d.incidentId}') as Map<String, dynamic>;
      sos.setActiveIncident(IncidentModel.fromJson(json));
      if (mounted) context.push('/tracking');
    } catch (e) {
      if (mounted) setState(() => _statusMsg = 'Could not open incident route: $e');
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _wsSub?.cancel();
    _wsStateSub?.cancel();
    _ws.dispose();
    _posSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final verified = _profile?['verification_status'] == 'verified';
    final avail = (_profile?['availability_status'] ?? 'offline').toString();
    final isOnDuty = avail == 'available' || avail == 'busy';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Responder Duty Console'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Center(
              child: StatusPill(
                label: _wsState == WsConnectionState.connected ? 'LIVE' : _wsState.name,
                color: _wsState == WsConnectionState.connected ? AppTokens.success : AppTokens.warning,
              ),
            ),
          ),
          IconButton(icon: const Icon(Icons.refresh), onPressed: _refresh),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            AppCard(
              borderColor: (verified ? AppTokens.success : AppTokens.warning).withValues(alpha: 0.45),
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  verified ? Icons.verified_outlined : Icons.pending_actions_outlined,
                  color: verified ? AppTokens.success : AppTokens.warning,
                ),
                title: Text('Verification: ${_profile?['verification_status'] ?? 'loading'}'),
                subtitle: Text('${_profile?['organization'] ?? ''} • ${_profile?['badge_or_license_no'] ?? ''}'),
              ),
            ),
            if (_statusMsg != null) ...[
              const SizedBox(height: 8),
              AppCard(
                borderColor: AppTokens.emergency.withValues(alpha: 0.45),
                child: Text(_statusMsg!, style: const TextStyle(color: AppTokens.emergency, fontSize: 13)),
              ),
            ],
            const SizedBox(height: 10),
            AppCard(
              child: Column(
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: isOnDuty,
                    onChanged: verified
                        ? (v) {
                            if (!v && avail == 'busy') {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Resolve your active dispatch before going offline.'),
                                ),
                              );
                              return;
                            }
                            _setAvailability(v ? 'available' : 'offline');
                          }
                        : null,
                    title: Text(
                      avail == 'busy'
                          ? 'On Active Dispatch (BUSY)'
                          : 'Availability: ${avail.toUpperCase()}',
                    ),
                    subtitle: Text(
                      _lastGpsSentAt != null
                          ? 'GPS synced at ${_lastGpsSentAt!.hour.toString().padLeft(2, '0')}:${_lastGpsSentAt!.minute.toString().padLeft(2, '0')}:${_lastGpsSentAt!.second.toString().padLeft(2, '0')}'
                          : 'Streams foreground GPS updates while on duty',
                    ),
                  ),
                  if (verified) ...[
                    const Divider(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.my_location_outlined, size: 18),
                        label: const Text('Push Current GPS Now'),
                        onPressed: () => _sendLocationUpdate(_activeAcceptedIncidentId),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
            const Text('Dispatch Assignments', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            if (_dispatches.isEmpty)
              const AppCard(
                child: Text(
                  'No dispatch offers yet. Keep availability ON to receive nearby SOS alerts.',
                  style: TextStyle(color: AppTokens.textSecondary),
                ),
              ),
            for (final d in _dispatches) ...[
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            d.incidentTitle ??
                                'Incident ${d.incidentId.length > 8 ? d.incidentId.substring(0, 8) : d.incidentId}',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                          ),
                        ),
                        StatusPill(
                          label: d.status,
                          color: d.status == 'accepted'
                              ? AppTokens.success
                              : d.status == 'offered'
                                  ? AppTokens.warning
                                  : AppTokens.textSecondary,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${(d.incidentCategory ?? 'sos').toUpperCase()} • '
                      'Incident: ${(d.incidentStatus ?? d.status).toUpperCase()} • '
                      '${(d.distanceMeters / 1000).toStringAsFixed(2)} km • '
                      'ETA ${((d.etaSeconds / 60).ceil()).clamp(1, 999)} min',
                      style: const TextStyle(fontSize: 12, color: AppTokens.textSecondary),
                    ),
                    if (d.incidentLatitude != null && d.incidentLongitude != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Location: ${d.incidentLatitude!.toStringAsFixed(5)}, ${d.incidentLongitude!.toStringAsFixed(5)}',
                        style: const TextStyle(fontSize: 12, color: AppTokens.textSecondary),
                      ),
                    ],
                    const SizedBox(height: 10),
                    if (d.status == 'offered') ...[
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton(onPressed: () => _accept(d), child: const Text('Accept')),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton(onPressed: () => _reject(d), child: const Text('Reject')),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.map_outlined),
                          label: const Text('Preview Route Map'),
                          onPressed: () => _openNavigationMap(d),
                        ),
                      ),
                    ] else if (d.status == 'accepted') ...[
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilledButton.tonalIcon(
                            icon: const Icon(Icons.navigation_outlined, size: 18),
                            label: const Text('Route & Track'),
                            onPressed: () => _openNavigationMap(d),
                          ),
                          if (d.incidentStatus != 'resolved' && d.incidentStatus != 'cancelled') ...[
                            OutlinedButton(
                              onPressed: () => _updateIncidentStatus(d.incidentId, 'en_route'),
                              child: const Text('En Route'),
                            ),
                            OutlinedButton(
                              onPressed: () => _updateIncidentStatus(d.incidentId, 'arrived'),
                              child: const Text('Arrived'),
                            ),
                            FilledButton(
                              onPressed: () => _updateIncidentStatus(d.incidentId, 'resolved'),
                              child: const Text('Resolve'),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],
          ],
        ),
      ),
    );
  }
}
