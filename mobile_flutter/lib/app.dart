import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_controller.dart';

class EmergencyResponseApp extends StatefulWidget {
  const EmergencyResponseApp({super.key});

  @override
  State<EmergencyResponseApp> createState() => _EmergencyResponseAppState();
}

class _EmergencyResponseAppState extends State<EmergencyResponseApp> {
  late final GoRouter _router;

  @override
  void initState() {
    super.initState();
    _router = AppRouter.createRouter();
  }

  @override
  Widget build(BuildContext context) {
    final themeCtrl = context.watch<ThemeController>();
    return MaterialApp.router(
      title: 'AERS Emergency Response',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeCtrl.mode,
      routerConfig: _router,
    );
  }
}
