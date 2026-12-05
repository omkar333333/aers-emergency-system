import 'dart:async';

import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../core/config/app_config.dart';
import '../core/location/location_service.dart';
import '../core/network/api_client.dart';
import '../core/storage/offline_sos_queue.dart';
import '../models/models.dart';

class SosProvider extends ChangeNotifier {
  final ApiClient apiClient;
  final LocationService locationService;
  final OfflineSosQueue queue;

  SosDeliveryState deliveryState = SosDeliveryState.pending;
  IncidentModel? activeIncident;
  String? assignedResponderId;
  String? assignedDispatchId;
  LocationCaptureResult? lastLocation;
  List<QueuedSosItem> pendingQueue = [];
  List<String> statusWarnings = [];
  String? errorMessage;
  bool demoMode = AppConfig.demoModeDefault;
  Timer? _retryTimer;

  SosProvider({
    required this.apiClient,
    LocationService? location,
    OfflineSosQueue? sosQueue,
  })  : locationService = location ?? LocationService(),
        queue = sosQueue ?? OfflineSosQueue();

  Future<void> initQueueWorker() async {
    pendingQueue = await queue.loadAll();
    notifyListeners();
    _retryTimer?.cancel();
    _retryTimer = Timer.periodic(const Duration(seconds: 5), (_) => flushPendingQueue());
    await flushPendingQueue();
  }

  void setActiveIncident(IncidentModel? incident) {
    activeIncident = incident;
    notifyListeners();
  }

  void clearSessionState() {
    activeIncident = null;
    assignedResponderId = null;
    assignedDispatchId = null;
    statusWarnings = [];
    errorMessage = null;
    deliveryState = SosDeliveryState.pending;
    notifyListeners();
  }

  /// Step 1: Capture real device GPS (never fabricated).
  /// Step 2: Persist locally & immediately submit SOS to FastAPI without waiting
  /// for routing, facility search, or ML.
  Future<void> triggerSos({
    required EmergencyCategory category,
    String? description,
  }) async {
    deliveryState = SosDeliveryState.pending;
    errorMessage = null;
    statusWarnings = [];
    notifyListeners();

    final loc = await locationService.captureRealLocation();
    lastLocation = loc;
    if (loc.warningMessage != null) {
      statusWarnings.add(loc.warningMessage!);
    }

    if (!loc.hasFix || loc.latitude == null || loc.longitude == null) {
      deliveryState = SosDeliveryState.failed;
      errorMessage = loc.warningMessage ??
          'Real GPS coordinates are unavailable. Enable GPS/Location permission and retry, or dial 112.';
      notifyListeners();
      return;
    }

    final item = QueuedSosItem(
      idempotencyKey: const Uuid().v4(),
      category: category.apiValue,
      title: 'SOS ${category.label} Emergency',
      description: description?.trim().isNotEmpty == true ? description!.trim() : null,
      latitude: loc.latitude!,
      longitude: loc.longitude!,
      accuracyMeters: loc.accuracyMeters,
      locationCapturedAt: loc.capturedAt ?? DateTime.now().toUtc(),
      state: SosDeliveryState.submitting,
      retryCount: 0,
      nextRetryAt: DateTime.now().toUtc(),
    );

    // Persist locally BEFORE network call so crashes or offline state never lose an SOS
    await queue.enqueueOrUpdate(item);
    pendingQueue = await queue.loadAll();
    deliveryState = SosDeliveryState.submitting;
    notifyListeners();

    await _submitQueueItem(item);
  }

  Future<void> _submitQueueItem(QueuedSosItem item) async {
    try {
      final res = await apiClient.request(
        'POST',
        '/incidents/sos',
        body: {
          'idempotency_key': item.idempotencyKey,
          'category': item.category,
          'title': item.title,
          'description': item.description,
          'latitude': item.latitude,
          'longitude': item.longitude,
          'accuracy_meters': item.accuracyMeters,
          'location_captured_at': item.locationCapturedAt.toIso8601String(),
          'is_demo': demoMode,
        },
      ) as Map<String, dynamic>;

      // Confirmed delivered ONLY after backend HTTP 201 confirmation
      activeIncident = IncidentModel.fromJson(res['incident'] as Map<String, dynamic>);
      assignedResponderId = res['assigned_responder_id'] as String?;
      assignedDispatchId = res['assigned_dispatch_id'] as String?;

      final serverWarnings = (res['warnings'] as List<dynamic>? ?? []).map((e) => e.toString());
      statusWarnings = {...statusWarnings, ...serverWarnings}.toList();
      await queue.removeDelivered(item.idempotencyKey);
      pendingQueue = await queue.loadAll();
      deliveryState = SosDeliveryState.delivered;
      errorMessage = null;
      notifyListeners();
    } on ApiException catch (e) {
      if (e.isNetworkError || e.isRateLimited) {
        final nextCount = item.retryCount + 1;
        final backoff = OfflineSosQueue.computeExponentialBackoff(item.retryCount);
        final updated = item.copyWith(
          state: SosDeliveryState.queuedOffline,
          retryCount: nextCount,
          nextRetryAt: DateTime.now().toUtc().add(backoff),
          lastError: e.message,
        );
        await queue.enqueueOrUpdate(updated);
        pendingQueue = await queue.loadAll();
        deliveryState = SosDeliveryState.queuedOffline;
        errorMessage = '${e.message} Auto-retrying in ${backoff.inSeconds}s.';
        notifyListeners();
      } else {
        final failed = item.copyWith(
          state: SosDeliveryState.failed,
          lastError: e.message,
        );
        await queue.enqueueOrUpdate(failed);
        pendingQueue = await queue.loadAll();
        deliveryState = SosDeliveryState.failed;
        errorMessage = e.message;
        notifyListeners();
      }
    }
  }

  Future<void> flushPendingQueue() async {
    final items = await queue.loadAll();
    final now = DateTime.now().toUtc();
    for (final item in items) {
      if (item.state == SosDeliveryState.queuedOffline && !item.nextRetryAt.isAfter(now)) {
        await _submitQueueItem(item);
      }
    }
  }

  @override
  void dispose() {
    _retryTimer?.cancel();
    super.dispose();
  }
}
