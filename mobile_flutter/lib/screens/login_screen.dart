import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/config/app_config.dart';
import '../core/theme/app_tokens.dart';
import '../state/auth_provider.dart';
import '../widgets/design_components.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _obscurePassword = true;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final ok = await context.read<AuthProvider>().login(_emailCtrl.text, _passCtrl.text);
    if (ok && mounted) {
      context.go('/home');
    }
  }

  Future<void> _dial112() async {
    final uri = Uri(scheme: 'tel', path: AppConfig.indiaEmergencyNumber);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  Future<String> _checkHealth() async {
    try {
      final res = await http
          .get(Uri.parse('${AppConfig.serverOrigin}/health'))
          .timeout(const Duration(seconds: 30));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        return 'Connected (${data['status'] ?? 'ok'}) to ${AppConfig.serverOrigin}';
      }
      return 'Server returned HTTP ${res.statusCode}';
    } catch (e) {
      return 'Cannot reach ${AppConfig.serverOrigin}: $e';
    }
  }

  void _openDemoToolsSheet() {
    String? pingResult;
    bool checking = false;
    showModalBottomSheet(
      context: context,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(AppTokens.s16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Demo & Server Tools', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: AppTokens.s12),
                OutlinedButton(
                  onPressed: () {
                    _emailCtrl.text = 'citizen@demo.ers.local';
                    _passCtrl.text = 'Citizen@12345';
                    Navigator.pop(sheetCtx);
                  },
                  child: const Text('Fill Demo Citizen Credentials'),
                ),
                const SizedBox(height: AppTokens.s8),
                OutlinedButton(
                  onPressed: () {
                    _emailCtrl.text = 'ambulance@demo.ers.local';
                    _passCtrl.text = 'Responder@12345';
                    Navigator.pop(sheetCtx);
                  },
                  child: const Text('Fill Demo Responder Credentials'),
                ),
                const SizedBox(height: AppTokens.s8),
                OutlinedButton.icon(
                  icon: const Icon(Icons.dns_outlined, size: 18),
                  label: Text('Server: ${AppConfig.serverOrigin}', overflow: TextOverflow.ellipsis),
                  onPressed: () async {
                    Navigator.pop(sheetCtx);
                    final ctrl = TextEditingController(text: AppConfig.apiBaseUrl);
                    await showDialog(
                      context: context,
                      builder: (dialogCtx) => AlertDialog(
                        title: const Text('Backend Server URL'),
                        content: TextField(
                          controller: ctrl,
                          decoration: const InputDecoration(hintText: 'https://.../api/v1'),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () async {
                              await AppConfig.resetToDefaultApiBaseUrl();
                              if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                            },
                            child: const Text('Reset Default'),
                          ),
                          TextButton(
                            onPressed: () => Navigator.pop(dialogCtx),
                            child: const Text('Cancel'),
                          ),
                          FilledButton(
                            onPressed: () async {
                              await AppConfig.setRuntimeApiBaseUrl(ctrl.text);
                              if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                            },
                            child: const Text('Save'),
                          ),
                        ],
                      ),
                    );
                    ctrl.dispose();
                    if (mounted) setState(() {});
                  },
                ),
                const SizedBox(height: AppTokens.s8),
                OutlinedButton.icon(
                  icon: checking
                      ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.wifi_find_outlined, size: 18),
                  label: Text(checking ? 'Checking server...' : 'Test Server Connection'),
                  onPressed: checking
                      ? null
                      : () async {
                          setSheetState(() {
                            checking = true;
                            pingResult = null;
                          });
                          final msg = await _checkHealth();
                          if (sheetCtx.mounted) {
                            setSheetState(() {
                              checking = false;
                              pingResult = msg;
                            });
                          }
                        },
                ),
                if (pingResult != null) ...[
                  const SizedBox(height: AppTokens.s8),
                  Text(
                    pingResult!,
                    style: TextStyle(
                      fontSize: 12,
                      color: pingResult!.startsWith('Connected') ? AppTokens.success : AppTokens.emergency,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppTokens.s24),
          children: [
            const SizedBox(height: AppTokens.s16),
            Center(
              child: Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(AppTokens.r16),
                ),
                child: Icon(
                  Icons.shield_outlined,
                  size: 32,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
            ),
            const SizedBox(height: AppTokens.s16),
            Text(
              'Welcome Back',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              'AI-Powered Emergency Response',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: isDark ? AppTokens.textSecondaryDark : AppTokens.textSecondary,
              ),
            ),
            const SizedBox(height: AppTokens.s24),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(labelText: 'Email Address'),
                  ),
                  const SizedBox(height: AppTokens.s12),
                  TextField(
                    controller: _passCtrl,
                    obscureText: _obscurePassword,
                    decoration: InputDecoration(
                      labelText: 'Password',
                      suffixIcon: IconButton(
                        icon: Icon(_obscurePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                        onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                      ),
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () {
                        auth.clearError();
                        context.push('/forgot-password');
                      },
                      child: const Text('Forgot Password?'),
                    ),
                  ),
                  if (auth.errorMessage != null) ...[
                    AppCard(
                      borderColor: AppTokens.emergency.withValues(alpha: 0.5),
                      padding: const EdgeInsets.all(10),
                      child: Text(
                        auth.errorMessage!,
                        style: const TextStyle(color: AppTokens.emergency, fontSize: 12),
                      ),
                    ),
                    const SizedBox(height: AppTokens.s8),
                  ],
                  FilledButton(
                    onPressed: auth.isLoading ? null : _submit,
                    child: auth.isLoading
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Text('Sign In'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppTokens.s16),
            AppCard(
              borderColor: AppTokens.emergency.withValues(alpha: 0.4),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  const Icon(Icons.phone_in_talk_outlined, color: AppTokens.emergency, size: 20),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text('Real Emergency in India? Dial 112', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                  ),
                  TextButton(onPressed: _dial112, child: const Text('CALL 112')),
                ],
              ),
            ),
            const SizedBox(height: AppTokens.s12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                TextButton(
                  onPressed: () {
                    auth.clearError();
                    context.push('/register');
                  },
                  child: const Text('Create Account'),
                ),
                const Text('•'),
                TextButton(
                  onPressed: _openDemoToolsSheet,
                  child: const Text('Demo & Server'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
