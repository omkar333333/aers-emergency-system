import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/config/app_config.dart';
import '../core/theme/app_tokens.dart';
import '../state/auth_provider.dart';
import '../widgets/design_components.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _badgeCtrl = TextEditingController();
  final _orgCtrl = TextEditingController();
  String _role = 'USER';
  String _responderType = 'ambulance';
  bool _consent = true;
  bool _obscurePassword = true;
  String? _localValidationError;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _passCtrl.dispose();
    _badgeCtrl.dispose();
    _orgCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _nameCtrl.text.trim();
    final email = _emailCtrl.text.trim();
    final phone = _phoneCtrl.text.trim();
    final pass = _passCtrl.text;

    String? validationErr;
    if (name.length < 2) {
      validationErr = 'Please enter your full name (at least 2 characters).';
    } else if (!email.contains('@') || !email.contains('.')) {
      validationErr = 'Please enter a valid email address.';
    } else if (!RegExp(r'^\+?[0-9\-\s]{7,20}$').hasMatch(phone)) {
      validationErr = 'Phone must be 7-20 digits (example: +919876543210).';
    } else if (pass.length < 8) {
      validationErr = 'Password must be at least 8 characters.';
    } else if (_role == 'RESPONDER' &&
        (_badgeCtrl.text.trim().isEmpty || _orgCtrl.text.trim().isEmpty)) {
      validationErr = 'Responders must enter Badge/License No and Organization.';
    }

    if (validationErr != null) {
      setState(() => _localValidationError = validationErr);
      return;
    }
    setState(() => _localValidationError = null);

    final auth = context.read<AuthProvider>();
    final ok = await auth.register(
      email: email,
      phone: phone,
      fullName: name,
      password: pass,
      role: _role,
      locationConsent: _consent,
      responderType: _responderType,
      badgeNo: _badgeCtrl.text.trim(),
      organization: _orgCtrl.text.trim(),
    );
    if (ok && mounted) {
      context.go('/home');
    } else if (!ok && mounted && auth.errorMessage != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(auth.errorMessage!)),
      );
    }
  }

  Future<void> _editServerUrl() async {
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
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final displayError = _localValidationError ?? auth.errorMessage;
    return Scaffold(
      appBar: AppBar(title: const Text('Create Account')),
      body: ListView(
        padding: const EdgeInsets.all(AppTokens.s24),
        children: [
          if (displayError != null) ...[
            AppCard(
              borderColor: AppTokens.emergency.withValues(alpha: 0.55),
              padding: const EdgeInsets.all(12),
              child: Text(displayError, style: const TextStyle(color: AppTokens.emergency, fontSize: 13)),
            ),
            const SizedBox(height: AppTokens.s12),
          ],
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'USER', label: Text('Citizen')),
                    ButtonSegment(value: 'RESPONDER', label: Text('Responder')),
                  ],
                  selected: {_role},
                  onSelectionChanged: (s) => setState(() => _role = s.first),
                ),
                const SizedBox(height: AppTokens.s16),
                TextField(
                  controller: _nameCtrl,
                  decoration: const InputDecoration(labelText: 'Full Name'),
                ),
                const SizedBox(height: AppTokens.s12),
                TextField(
                  controller: _emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Email'),
                ),
                const SizedBox(height: AppTokens.s12),
                TextField(
                  controller: _phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Phone (+91...)'),
                ),
                const SizedBox(height: AppTokens.s12),
                TextField(
                  controller: _passCtrl,
                  obscureText: _obscurePassword,
                  decoration: InputDecoration(
                    labelText: 'Password (min 8 chars)',
                    suffixIcon: IconButton(
                      icon: Icon(_obscurePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                      onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                    ),
                  ),
                ),
                if (_role == 'RESPONDER') ...[
                  const SizedBox(height: AppTokens.s12),
                  DropdownButtonFormField<String>(
                    initialValue: _responderType,
                    decoration: const InputDecoration(labelText: 'Responder Category'),
                    items: const [
                      DropdownMenuItem(value: 'ambulance', child: Text('Medical / Ambulance')),
                      DropdownMenuItem(value: 'police', child: Text('Police')),
                      DropdownMenuItem(value: 'fire', child: Text('Fire Brigade')),
                      DropdownMenuItem(value: 'rescue', child: Text('Rescue')),
                      DropdownMenuItem(value: 'other', child: Text('Other Authorized Support')),
                    ],
                    onChanged: (v) => setState(() => _responderType = v ?? 'ambulance'),
                  ),
                  const SizedBox(height: AppTokens.s12),
                  TextField(
                    controller: _badgeCtrl,
                    decoration: const InputDecoration(labelText: 'Badge / License No'),
                  ),
                  const SizedBox(height: AppTokens.s12),
                  TextField(
                    controller: _orgCtrl,
                    decoration: const InputDecoration(labelText: 'Organization'),
                  ),
                ],
                const SizedBox(height: AppTokens.s8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _consent,
                  onChanged: (v) => setState(() => _consent = v),
                  title: const Text('Consent to Emergency Location Sharing'),
                ),
                const SizedBox(height: AppTokens.s8),
                FilledButton(
                  onPressed: auth.isLoading ? null : _submit,
                  child: auth.isLoading
                      ? const SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Text('Create Account'),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppTokens.s12),
          TextButton.icon(
            icon: const Icon(Icons.dns_outlined, size: 16),
            label: Text('Server: ${AppConfig.serverOrigin} (Tap to edit)', overflow: TextOverflow.ellipsis),
            onPressed: _editServerUrl,
          ),
        ],
      ),
    );
  }
}
