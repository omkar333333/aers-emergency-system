import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'core/config/app_config.dart';
import 'core/theme/theme_controller.dart';
import 'state/auth_provider.dart';
import 'state/sos_provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppConfig.loadRuntimeConfig();
  final themeController = ThemeController();
  await themeController.load();
  final authProvider = AuthProvider();
  final sosProvider = SosProvider(apiClient: authProvider.apiClient);

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: themeController),
        ChangeNotifierProvider.value(value: authProvider),
        ChangeNotifierProvider.value(value: sosProvider),
      ],
      child: const EmergencyResponseApp(),
    ),
  );
}
