import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import '../../models/models.dart';

class QueuedSosItem {
  final String idempotencyKey;
  final String category;
  final String title;
  final String? description;
  final double latitude;
  final double longitude;
  final double? accuracyMeters;
  final DateTime locationCapturedAt;
  final SosDeliveryState state;
  final int retryCount;
  final DateTime nextRetryAt;
  final String? lastError;

  QueuedSosItem({
    required this.idempotencyKey,
    required this.category,
    required this.title,
    this.description,
    required this.latitude,
    required this.longitude,
    this.accuracyMeters,
    required this.locationCapturedAt,
    required this.state,
    required this.retryCount,
    required this.nextRetryAt,
    this.lastError,
  });

  Map<String, dynamic> toJson() => {
        'idempotency_key': idempotencyKey,
        'category': category,
        'title': title,
        'description': description,
        'latitude': latitude,
        'longitude': longitude,
        'accuracy_meters': accuracyMeters,
        'location_captured_at': locationCapturedAt.toIso8601String(),
        'state': state.name,
        'retry_count': retryCount,
        'next_retry_at': nextRetryAt.toIso8601String(),
        'last_error': lastError,
      };

  factory QueuedSosItem.fromJson(Map<String, dynamic> json) {
    return QueuedSosItem(
      idempotencyKey: json['idempotency_key'] as String,
      category: json['category'] as String,
      title: json['title'] as String,
      description: json['description'] as String?,
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
      accuracyMeters: (json['accuracy_meters'] as num?)?.toDouble(),
      locationCapturedAt: DateTime.parse(json['location_captured_at'] as String),
      state: SosDeliveryState.values.firstWhere(
        (e) => e.name == json['state'],
        orElse: () => SosDeliveryState.pending,
      ),
      retryCount: json['retry_count'] as int? ?? 0,
      nextRetryAt: DateTime.parse(json['next_retry_at'] as String),
      lastError: json['last_error'] as String?,
    );
  }

  QueuedSosItem copyWith({
    SosDeliveryState? state,
    int? retryCount,
    DateTime? nextRetryAt,
    String? lastError,
  }) {
    return QueuedSosItem(
      idempotencyKey: idempotencyKey,
      category: category,
      title: title,
      description: description,
      latitude: latitude,
      longitude: longitude,
      accuracyMeters: accuracyMeters,
      locationCapturedAt: locationCapturedAt,
      state: state ?? this.state,
      retryCount: retryCount ?? this.retryCount,
      nextRetryAt: nextRetryAt ?? this.nextRetryAt,
      lastError: lastError ?? this.lastError,
    );
  }
}

/// Durable local queue for pending SOS requests.
/// Never silently discards an SOS; uses exponential backoff retries with idempotency keys.
class OfflineSosQueue {
  static const _storageKey = 'ers_offline_sos_queue_v1';

  static Duration computeExponentialBackoff(int retryCount) {
    final seconds = min(64, pow(2, retryCount + 1).toInt());
    return Duration(seconds: seconds);
  }

  Future<List<QueuedSosItem>> loadAll() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    if (raw == null || raw.isEmpty) return [];
    final list = jsonDecode(raw) as List<dynamic>;
    return list
        .map((e) => QueuedSosItem.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<void> _saveAll(List<QueuedSosItem> items) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _storageKey,
      jsonEncode(items.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> enqueueOrUpdate(QueuedSosItem item) async {
    final items = await loadAll();
    final idx = items.indexWhere((e) => e.idempotencyKey == item.idempotencyKey);
    if (idx >= 0) {
      items[idx] = item;
    } else {
      items.add(item);
    }
    await _saveAll(items);
  }

  Future<void> removeDelivered(String idempotencyKey) async {
    final items = await loadAll();
    items.removeWhere((e) => e.idempotencyKey == idempotencyKey);
    await _saveAll(items);
  }
}
