import 'package:go_router/go_router.dart';

import '../../models/models.dart';
import '../../screens/category_selection_screen.dart';
import '../../screens/contacts_screen.dart';
import '../../screens/forgot_password_screen.dart';
import '../../screens/history_screen.dart';
import '../../screens/home_screen.dart';
import '../../screens/login_screen.dart';
import '../../screens/maps_screen.dart';
import '../../screens/notifications_screen.dart';
import '../../screens/onboarding_screen.dart';
import '../../screens/profile_screen.dart';
import '../../screens/register_screen.dart';
import '../../screens/responder_dashboard_screen.dart';
import '../../screens/settings_screen.dart';
import '../../screens/sos_screen.dart';
import '../../screens/splash_screen.dart';
import '../../screens/tracking_screen.dart';

class AppRouter {
  static GoRouter createRouter() {
    return GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(path: '/', builder: (_, __) => const SplashScreen()),
        GoRoute(path: '/onboarding', builder: (_, __) => const OnboardingScreen()),
        GoRoute(path: '/login', builder: (_, __) => const LoginScreen()),
        GoRoute(path: '/register', builder: (_, __) => const RegisterScreen()),
        GoRoute(path: '/forgot-password', builder: (_, __) => const ForgotPasswordScreen()),
        GoRoute(path: '/home', builder: (_, __) => const HomeScreen()),
        GoRoute(
          path: '/sos',
          builder: (_, state) => SosScreen(
            initialCategory: state.extra is EmergencyCategory
                ? state.extra as EmergencyCategory
                : null,
          ),
        ),
        GoRoute(path: '/categories', builder: (_, __) => const CategorySelectionScreen()),
        GoRoute(path: '/maps', builder: (_, __) => const MapsScreen()),
        GoRoute(path: '/tracking', builder: (_, __) => const TrackingScreen()),
        GoRoute(path: '/contacts', builder: (_, __) => const ContactsScreen()),
        GoRoute(path: '/notifications', builder: (_, __) => const NotificationsScreen()),
        GoRoute(path: '/history', builder: (_, __) => const HistoryScreen()),
        GoRoute(path: '/profile', builder: (_, __) => const ProfileScreen()),
        GoRoute(path: '/settings', builder: (_, __) => const SettingsScreen()),
        GoRoute(path: '/responder', builder: (_, __) => const ResponderDashboardScreen()),
      ],
    );
  }
}
