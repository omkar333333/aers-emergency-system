import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/theme/app_tokens.dart';
import '../state/auth_provider.dart';
import '../widgets/design_components.dart';

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _emailCtrl = TextEditingController();
  final _tokenCtrl = TextEditingController();
  final _newPassCtrl = TextEditingController();

  bool _requested = false;
  bool _loading = false;
  String? _status;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _tokenCtrl.dispose();
    _newPassCtrl.dispose();
    super.dispose();
  }

  Future<void> _requestReset() async {
    setState(() {
      _loading = true;
      _status = null;
    });
    try {
      final res = await context.read<AuthProvider>().requestPasswordReset(_emailCtrl.text);
      if (mounted) {
        setState(() {
          _requested = true;
          _loading = false;
          if (res['demo_reset_token'] != null) {
            _tokenCtrl.text = res['demo_reset_token'].toString();
            _status = 'Demo Mode reset token issued and filled automatically.';
          } else {
            _status = res['message']?.toString();
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _status = e.toString();
        });
      }
    }
  }

  Future<void> _confirmReset() async {
    setState(() {
      _loading = true;
      _status = null;
    });
    try {
      await context.read<AuthProvider>().resetPassword(_tokenCtrl.text, _newPassCtrl.text);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Password reset successful. Please sign in.')),
        );
        context.go('/login');
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _status = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Reset Password')),
      body: ListView(
        padding: const EdgeInsets.all(AppTokens.s24),
        children: [
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Account Recovery', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                const Text(
                  'Enter your registered email to request a time-limited reset token.',
                  style: TextStyle(fontSize: 13, color: AppTokens.textSecondary),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Email Address'),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: _loading ? null : _requestReset,
                  child: const Text('Request Reset Token'),
                ),
                if (_requested) ...[
                  const SizedBox(height: 20),
                  TextField(
                    controller: _tokenCtrl,
                    decoration: const InputDecoration(labelText: 'Reset Token'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _newPassCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'New Password (min 8 chars)'),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: _loading ? null : _confirmReset,
                    child: const Text('Update Password'),
                  ),
                ],
                if (_status != null) ...[
                  const SizedBox(height: 12),
                  Text(_status!, style: const TextStyle(fontSize: 12, color: AppTokens.accent)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
