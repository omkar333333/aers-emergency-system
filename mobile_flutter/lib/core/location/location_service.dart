import 'dart:async';

import 'package:geolocator/geolocator.dart';

import '../config/app_config.dart';

enum LocationCaptureIssue {
  none,
  gpsDisabled,
  permissionDenied,
  permissionPermanentlyDenied,
  lowAccuracy,
  staleFix,
  unavailable,
}

class LocationCaptureResult {
  final bool hasFix;
  final double? latitude;
  final double? longitude;
  final double? accuracyMeters;
  final DateTime? capturedAt;
  final bool isLastKnown;
  final LocationCaptureIssue issue;
  final String? warningMessage;

  const LocationCaptureResult({
    required this.hasFix,
    this.latitude,
    this.longitude,
    this.accuracyMeters,
    this.capturedAt,
    this.isLastKnown = false,
    required this.issue,
    this.warningMessage,
  });
}

class LocationService {
  /// Returns an immediate OS last-known position if permission is already granted.
  Future<LocationCaptureResult?> getImmediateLastKnown() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return null;
      final perm = await Geolocator.checkPermission();
      if (perm != LocationPermission.always && perm != LocationPermission.whileInUse) {
        return null;
      }
      final last = await Geolocator.getLastKnownPosition();
      if (last == null) return null;
      return _evaluatePosition(last, isLastKnown: true);
    } catch (_) {
      return null;
    }
  }

  /// Captures real device GPS using Geolocator (uses fresh cached OS fix if <60s
  /// old, otherwise fetches a live fix with a 4s timeout and falls back to last-known).
  /// Never returns fabricated coordinates.
  Future<LocationCaptureResult> captureRealLocation() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      return const LocationCaptureResult(
        hasFix: false,
        issue: LocationCaptureIssue.gpsDisabled,
        warningMessage:
            'GPS / Location Services are turned off on this device. Enable Location to capture your coordinates or dial 112.',
      );
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    if (permission == LocationPermission.denied) {
      return const LocationCaptureResult(
        hasFix: false,
        issue: LocationCaptureIssue.permissionDenied,
        warningMessage:
            'Location permission denied. Grant location permission to share your real GPS coordinates.',
      );
    }

    if (permission == LocationPermission.deniedForever) {
      return const LocationCaptureResult(
        hasFix: false,
        issue: LocationCaptureIssue.permissionPermanentlyDenied,
        warningMessage:
            'Location permission is permanently denied. Enable it in Android App Settings.',
      );
    }

    // Fast path: if OS already has a fresh (<60s), accurate real fix, return immediately
    final quickLast = await Geolocator.getLastKnownPosition();
    if (quickLast != null) {
      final age = DateTime.now().toUtc().difference(quickLast.timestamp.toUtc()).inSeconds;
      if (age <= 60 && quickLast.accuracy <= AppConfig.maxAcceptableGpsAccuracyMeters) {
        return _evaluatePosition(quickLast, isLastKnown: false);
      }
    }

    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 4),
        ),
      );
      return _evaluatePosition(pos, isLastKnown: false);
    } catch (_) {
      final lastKnown = quickLast ?? await Geolocator.getLastKnownPosition();
      if (lastKnown != null) {
        final evaluated = _evaluatePosition(lastKnown, isLastKnown: true);
        return LocationCaptureResult(
          hasFix: true,
          latitude: evaluated.latitude,
          longitude: evaluated.longitude,
          accuracyMeters: evaluated.accuracyMeters,
          capturedAt: evaluated.capturedAt,
          isLastKnown: true,
          issue: LocationCaptureIssue.staleFix,
          warningMessage:
              'Live GPS timed out; using device last-known GPS fix (${evaluated.warningMessage ?? 'may be outdated'}).',
        );
      }
      return const LocationCaptureResult(
        hasFix: false,
        issue: LocationCaptureIssue.unavailable,
        warningMessage:
            'Unable to acquire GPS fix indoors or without signal. Move near open sky and retry, or dial 112.',
      );
    }
  }

  LocationCaptureResult _evaluatePosition(Position pos, {required bool isLastKnown}) {
    final captured = pos.timestamp.toUtc();
    final ageSec = DateTime.now().toUtc().difference(captured).inSeconds;
    if (ageSec > AppConfig.staleLocationSeconds) {
      return LocationCaptureResult(
        hasFix: true,
        latitude: pos.latitude,
        longitude: pos.longitude,
        accuracyMeters: pos.accuracy,
        capturedAt: captured,
        isLastKnown: isLastKnown,
        issue: LocationCaptureIssue.staleFix,
        warningMessage: 'GPS fix is ${ageSec}s old (stale).',
      );
    }
    if (pos.accuracy > AppConfig.maxAcceptableGpsAccuracyMeters) {
      return LocationCaptureResult(
        hasFix: true,
        latitude: pos.latitude,
        longitude: pos.longitude,
        accuracyMeters: pos.accuracy,
        capturedAt: captured,
        isLastKnown: isLastKnown,
        issue: LocationCaptureIssue.lowAccuracy,
        warningMessage:
            'Low GPS accuracy (${pos.accuracy.toStringAsFixed(0)}m > ${AppConfig.maxAcceptableGpsAccuracyMeters.toInt()}m).',
      );
    }
    return LocationCaptureResult(
      hasFix: true,
      latitude: pos.latitude,
      longitude: pos.longitude,
      accuracyMeters: pos.accuracy,
      capturedAt: captured,
      isLastKnown: isLastKnown,
      issue: LocationCaptureIssue.none,
    );
  }

  Stream<Position> watchPositionStream({int distanceFilterMeters = 15}) {
    return Geolocator.getPositionStream(
      locationSettings: LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: distanceFilterMeters,
      ),
    );
  }

  Future<bool> openLocationSettings() => Geolocator.openLocationSettings();
  Future<bool> openAppSettings() => Geolocator.openAppSettings();
}
