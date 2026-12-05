import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/theme/app_tokens.dart';
import '../state/auth_provider.dart';
import '../state/sos_provider.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    final auth = context.read<AuthProvider>();
    final sos = context.read<SosProvider>();
    unawaited(sos.initQueueWorker());

    final prefs = await SharedPreferences.getInstance();
    final onboarded = prefs.getBool('ers_onboarded') ?? false;
    bool restored = false;
    try {
      restored = await auth.restoreSession().timeout(const Duration(seconds: 3));
    } catch (_) {
      restored = false;
    }

    if (!mounted) return;
    if (!onboarded) {
      context.go('/onboarding');
    } else if (restored) {
      context.go('/home');
    } else {
      context.go('/login');
    }
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: AppTokens.primary,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.shield_outlined, size: 64, color: AppTokens.emergency),
            SizedBox(height: 16),
            Text(
              'AI Emergency Response',
              style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w700),
            ),
            SizedBox(height: 6),
            Text(
              'Academic Prototype • India Fallback: 112',
              style: TextStyle(color: Colors.white70, fontSize: 13),
            ),
            SizedBox(height: 24),
            CircularProgressIndicator(color: AppTokens.emergency),
          ],
        ),
      ),
    );
  }
}
