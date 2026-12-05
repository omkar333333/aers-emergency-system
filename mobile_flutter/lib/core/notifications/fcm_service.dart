import 'package:firebase_messaging/firebase_messaging.dart';

import '../network/api_client.dart';

class FcmService {
  final ApiClient _api;

  FcmService(this._api);

  Future<String?> registerTokenIfAvailable() async {
    try {
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(alert: true, badge: true, sound: true);
      final token = await messaging.getToken();
      if (token != null && token.isNotEmpty) {
        await _api.request(
          'POST',
          '/users/me/device-tokens',
          body: {'token': token, 'platform': 'android'},
        );
      }
      return token;
    } catch (_) {
      // Graceful fallback in academic Demo Mode / emulators without Google Play Services
      return null;
    }
  }
}
