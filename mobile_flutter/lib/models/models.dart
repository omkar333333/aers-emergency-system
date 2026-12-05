enum EmergencyCategory {
  medical,
  accident,
  fire,
  personalSafety,
  naturalDisaster,
  other,
}

extension EmergencyCategoryX on EmergencyCategory {
  String get apiValue {
    switch (this) {
      case EmergencyCategory.medical:
        return 'medical';
      case EmergencyCategory.accident:
        return 'accident';
      case EmergencyCategory.fire:
        return 'fire';
      case EmergencyCategory.personalSafety:
        return 'personal_safety';
      case EmergencyCategory.naturalDisaster:
        return 'natural_disaster';
      case EmergencyCategory.other:
        return 'other';
    }
  }

  String get label {
    switch (this) {
      case EmergencyCategory.medical:
        return 'Medical';
      case EmergencyCategory.accident:
        return 'Accident';
      case EmergencyCategory.fire:
        return 'Fire';
      case EmergencyCategory.personalSafety:
        return 'Personal Safety';
      case EmergencyCategory.naturalDisaster:
        return 'Natural Disaster';
      case EmergencyCategory.other:
        return 'Other';
    }
  }

  static EmergencyCategory fromApi(String? value) {
    return EmergencyCategory.values.firstWhere(
      (e) => e.apiValue == value,
      orElse: () => EmergencyCategory.other,
    );
  }
}

enum SosDeliveryState {
  pending,
  queuedOffline,
  submitting,
  delivered,
  failed,
}

class UserProfile {
  final String id;
  final String email;
  final String phone;
  final String fullName;
  final String role;
  final bool locationConsentGranted;
  final String? bloodGroup;
  final String? medicalNotes;
  final String? profileImageUrl;

  UserProfile({
    required this.id,
    required this.email,
    required this.phone,
    required this.fullName,
    required this.role,
    required this.locationConsentGranted,
    this.bloodGroup,
    this.medicalNotes,
    this.profileImageUrl,
  });

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      id: json['id'] as String,
      email: json['email'] as String,
      phone: json['phone'] as String,
      fullName: json['full_name'] as String,
      role: json['role'] as String,
      locationConsentGranted: json['location_consent_granted'] as bool? ?? false,
      bloodGroup: json['blood_group'] as String?,
      medicalNotes: json['medical_notes'] as String?,
      profileImageUrl: json['profile_image_url'] as String?,
    );
  }
}

class EmergencyContactModel {
  final String id;
  final String name;
  final String phone;
  final String relationshipLabel;
  final int priority;
  final bool notifyOnSos;

  EmergencyContactModel({
    required this.id,
    required this.name,
    required this.phone,
    required this.relationshipLabel,
    required this.priority,
    required this.notifyOnSos,
  });

  factory EmergencyContactModel.fromJson(Map<String, dynamic> json) {
    return EmergencyContactModel(
      id: json['id'] as String,
      name: json['name'] as String,
      phone: json['phone'] as String,
      relationshipLabel: json['relationship_label'] as String,
      priority: json['priority'] as int? ?? 1,
      notifyOnSos: json['notify_on_sos'] as bool? ?? true,
    );
  }
}

class IncidentModel {
  final String id;
  final String category;
  final String status;
  final String severity;
  final String title;
  final String? description;
  final double latitude;
  final double longitude;
  final double? accuracyMeters;
  final bool isLocationStale;
  final bool isLowAccuracy;
  final bool isDemo;
  final DateTime createdAt;

  IncidentModel({
    required this.id,
    required this.category,
    required this.status,
    required this.severity,
    required this.title,
    this.description,
    required this.latitude,
    required this.longitude,
    this.accuracyMeters,
    required this.isLocationStale,
    required this.isLowAccuracy,
    required this.isDemo,
    required this.createdAt,
  });

  factory IncidentModel.fromJson(Map<String, dynamic> json) {
    return IncidentModel(
      id: json['id'] as String,
      category: json['category'] as String,
      status: json['status'] as String,
      severity: json['severity'] as String,
      title: json['title'] as String,
      description: json['description'] as String?,
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
      accuracyMeters: (json['accuracy_meters'] as num?)?.toDouble(),
      isLocationStale: json['is_location_stale'] as bool? ?? false,
      isLowAccuracy: json['is_low_accuracy'] as bool? ?? false,
      isDemo: json['is_demo'] as bool? ?? true,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }
}

class DispatchOfferModel {
  final String id;
  final String incidentId;
  final String responderId;
  final String status;
  final double distanceMeters;
  final int etaSeconds;
  final int attemptNumber;
  final String? incidentTitle;
  final String? incidentCategory;
  final String? incidentStatus;
  final String? incidentSeverity;
  final double? incidentLatitude;
  final double? incidentLongitude;

  DispatchOfferModel({
    required this.id,
    required this.incidentId,
    required this.responderId,
    required this.status,
    required this.distanceMeters,
    required this.etaSeconds,
    required this.attemptNumber,
    this.incidentTitle,
    this.incidentCategory,
    this.incidentStatus,
    this.incidentSeverity,
    this.incidentLatitude,
    this.incidentLongitude,
  });

  factory DispatchOfferModel.fromJson(Map<String, dynamic> json) {
    return DispatchOfferModel(
      id: json['id'] as String,
      incidentId: json['incident_id'] as String,
      responderId: json['responder_id'] as String,
      status: json['status'] as String,
      distanceMeters: (json['distance_meters'] as num).toDouble(),
      etaSeconds: json['eta_seconds'] as int,
      attemptNumber: json['attempt_number'] as int? ?? 1,
      incidentTitle: json['incident_title'] as String?,
      incidentCategory: json['incident_category'] as String?,
      incidentStatus: json['incident_status'] as String?,
      incidentSeverity: json['incident_severity'] as String?,
      incidentLatitude: (json['incident_latitude'] as num?)?.toDouble(),
      incidentLongitude: (json['incident_longitude'] as num?)?.toDouble(),
    );
  }
}

class NotificationModel {
  final String id;
  final String title;
  final String body;
  final String channel;
  final String status;
  final DateTime createdAt;

  NotificationModel({
    required this.id,
    required this.title,
    required this.body,
    required this.channel,
    required this.status,
    required this.createdAt,
  });

  factory NotificationModel.fromJson(Map<String, dynamic> json) {
    return NotificationModel(
      id: json['id'] as String,
      title: json['title'] as String,
      body: json['body'] as String,
      channel: json['channel'] as String,
      status: json['status'] as String,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }
}
