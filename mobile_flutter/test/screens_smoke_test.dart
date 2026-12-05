import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:emergency_response_app/core/network/api_client.dart';
import 'package:emergency_response_app/core/storage/secure_storage_service.dart';
import 'package:emergency_response_app/core/theme/app_theme.dart';
import 'package:emergency_response_app/core/theme/theme_controller.dart';
import 'package:emergency_response_app/models/models.dart';
import 'package:emergency_response_app/screens/category_selection_screen.dart';
import 'package:emergency_response_app/screens/contacts_screen.dart';
import 'package:emergency_response_app/screens/forgot_password_screen.dart';
import 'package:emergency_response_app/screens/history_screen.dart';
import 'package:emergency_response_app/screens/home_screen.dart';
import 'package:emergency_response_app/screens/login_screen.dart';
import 'package:emergency_response_app/screens/notifications_screen.dart';
import 'package:emergency_response_app/screens/onboarding_screen.dart';
import 'package:emergency_response_app/screens/profile_screen.dart';
import 'package:emergency_response_app/screens/register_screen.dart';
import 'package:emergency_response_app/screens/responder_dashboard_screen.dart';
import 'package:emergency_response_app/screens/settings_screen.dart';
import 'package:emergency_response_app/screens/sos_screen.dart';
import 'package:emergency_response_app/screens/tracking_screen.dart';
import 'package:emergency_response_app/state/auth_provider.dart';
import 'package:emergency_response_app/state/sos_provider.dart';

class _FakeSecureStorage extends SecureStorageService {
  String? _access = 'fake-access';
  String? _refresh = 'fake-refresh';
  String? _role = 'RESPONDER';
  String? _uid = 'user-1';

  @override
  Future<void> saveSession({
    required String accessToken,
    required String refreshToken,
    required String role,
    required String userId,
  }) async {
    _access = accessToken;
    _refresh = refreshToken;
    _role = role;
    _uid = userId;
  }

  @override
  Future<String?> getAccessToken() async => _access;
  @override
  Future<String?> getRefreshToken() async => _refresh;
  @override
  Future<String?> getRole() async => _role;
  @override
  Future<String?> getUserId() async => _uid;
  @override
  Future<void> clearSession() async {
    _access = null;
    _refresh = null;
  }
}

http.Client _buildMockHttp() {
  return MockClient((req) async {
    final path = req.url.path;
    if (path.endsWith('/incidents/active') || path.endsWith('/incidents')) {
      return http.Response(
        jsonEncode([
          {
            'id': 'inc-1',
            'category': 'medical',
            'status': 'assigned',
            'severity': 'high',
            'title': 'SOS Medical Alert',
            'latitude': 28.63,
            'longitude': 77.21,
            'is_location_stale': false,
            'is_low_accuracy': false,
            'is_demo': true,
            'created_at': '2026-12-05T10:00:00Z',
          }
        ]),
        200,
      );
    }
    if (path.endsWith('/incidents/inc-1')) {
      return http.Response(
        jsonEncode({
          'id': 'inc-1',
          'category': 'medical',
          'status': 'assigned',
          'severity': 'high',
          'title': 'SOS Medical Alert',
          'latitude': 28.63,
          'longitude': 77.21,
          'is_location_stale': false,
          'is_low_accuracy': false,
          'is_demo': true,
          'created_at': '2026-12-05T10:00:00Z',
        }),
        200,
      );
    }
    if (path.endsWith('/incidents/inc-1/events')) {
      return http.Response(
        jsonEncode([
          {
            'id': 'ev-1',
            'event_type': 'sos_created',
            'new_status': 'assigned',
            'created_at': '2026-12-05T10:00:00Z',
          }
        ]),
        200,
      );
    }
    if (path.endsWith('/responders/incident/inc-1/track')) {
      return http.Response(
        jsonEncode([
          {
            'id': 'pt-1',
            'responder_id': 'resp-1',
            'organization': 'Demo EMS',
            'responder_type': 'ambulance',
            'latitude': 28.6301,
            'longitude': 77.2101,
            'recorded_at': '2026-12-05T10:01:00Z',
            'is_stale': false,
          }
        ]),
        200,
      );
    }
    if (path.endsWith('/contacts')) {
      return http.Response(
        jsonEncode([
          {
            'id': 'c-1',
            'name': 'Priya',
            'phone': '+919900000099',
            'relationship_label': 'Sister',
            'priority': 1,
            'notify_on_sos': true,
          }
        ]),
        200,
      );
    }
    if (path.endsWith('/notifications')) {
      return http.Response(
        jsonEncode([
          {
            'id': 'n-1',
            'title': 'SOS Confirmed',
            'body': 'Responder dispatched',
            'channel': 'demo_simulated',
            'status': 'sent',
            'created_at': '2026-12-05T10:00:00Z',
          }
        ]),
        200,
      );
    }
    if (path.endsWith('/responders/me')) {
      return http.Response(
        jsonEncode({
          'id': 'resp-1',
          'verification_status': 'verified',
          'availability_status': 'available',
          'organization': 'Demo EMS',
          'badge_or_license_no': 'AMB-01',
        }),
        200,
      );
    }
    if (path.endsWith('/dispatch/me')) {
      return http.Response(
        jsonEncode([
          {
            'id': 'disp-1',
            'incident_id': 'inc-1',
            'responder_id': 'resp-1',
            'status': 'offered',
            'distance_meters': 1200.0,
            'eta_seconds': 180,
            'attempt_number': 1,
          }
        ]),
        200,
      );
    }
    return http.Response('{}', 200);
  });
}

Widget _wrapScreen(Widget child, {ThemeMode mode = ThemeMode.light}) {
  final storage = _FakeSecureStorage();
  final api = ApiClient(storage: storage, client: _buildMockHttp());
  final auth = AuthProvider(api: api, secureStorage: storage);
  auth.currentUser = UserProfile(
    id: 'user-1',
    email: 'citizen@demo.ers.local',
    phone: '+919900000002',
    fullName: 'Aarav Sharma',
    role: 'RESPONDER',
    locationConsentGranted: true,
    bloodGroup: 'O+',
  );
  final sos = SosProvider(apiClient: api);
  final theme = ThemeController();

  return MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: theme),
      ChangeNotifierProvider.value(value: auth),
      ChangeNotifierProvider.value(value: sos),
    ],
    child: MaterialApp(
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: mode,
      home: child,
    ),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('All core screens render cleanly in Light and Dark themes', (tester) async {
    final screens = <Widget>[
      const OnboardingScreen(),
      const LoginScreen(),
      const RegisterScreen(),
      const ForgotPasswordScreen(),
      const HomeScreen(),
      const CategorySelectionScreen(),
      const SosScreen(),
      const HistoryScreen(),
      const ContactsScreen(),
      const NotificationsScreen(),
      const ProfileScreen(),
      const SettingsScreen(),
      const ResponderDashboardScreen(),
      const TrackingScreen(),
    ];

    for (final screen in screens) {
      await tester.pumpWidget(_wrapScreen(screen, mode: ThemeMode.light));
      await tester.pump();
      expect(tester.takeException(), isNull, reason: 'Light theme failed for ${screen.runtimeType}');

      await tester.pumpWidget(_wrapScreen(screen, mode: ThemeMode.dark));
      await tester.pump();
      expect(tester.takeException(), isNull, reason: 'Dark theme failed for ${screen.runtimeType}');
    }
  });
}
