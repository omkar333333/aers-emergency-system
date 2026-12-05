import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/config/app_config.dart';
import '../core/location/location_service.dart';
import '../core/theme/app_tokens.dart';
import '../core/theme/theme_controller.dart';
import '../state/auth_provider.dart';
import '../state/sos_provider.dart';
import '../widgets/design_components.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _pushAlerts = true;
  final _serverCtrl = TextEditingController(text: AppConfig.apiBaseUrl);

  @override
  void initState() {
    super.initState();
    _loadPrefs();
  }

  @override
  void dispose() {
    _serverCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveServerUrl() async {
    await AppConfig.setRuntimeApiBaseUrl(_serverCtrl.text);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Backend URL set to ${AppConfig.apiBaseUrl}')),
      );
    }
  }

  Future<void> _loadPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      setState(() => _pushAlerts = prefs.getBool('ers_push_alerts') ?? true);
    }
  }

  Future<void> _togglePush(bool v) async {
    setState(() => _pushAlerts = v);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('ers_push_alerts', v);
  }

  @override
  Widget build(BuildContext context) {
    final themeCtrl = context.watch<ThemeController>();
    final auth = context.watch<AuthProvider>();
    final loc = LocationService();

    return Scaffold(
      appBar: AppBar(title: const Text('Settings & Preferences')),
      body: ListView(
        padding: const EdgeInsets.all(AppTokens.s16),
        children: [
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Appearance Theme', style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 6),
                const Text(
                  'Applies instantly across the entire app and persists across restarts.',
                  style: TextStyle(fontSize: 12, color: AppTokens.textSecondary),
                ),
                const SizedBox(height: 12),
                SegmentedButton<ThemeMode>(
                  segments: const [
                    ButtonSegment(value: ThemeMode.light, icon: Icon(Icons.light_mode_outlined), label: Text('Light')),
                    ButtonSegment(value: ThemeMode.dark, icon: Icon(Icons.dark_mode_outlined), label: Text('Dark')),
                    ButtonSegment(value: ThemeMode.system, icon: Icon(Icons.brightness_auto_outlined), label: Text('System')),
                  ],
                  selected: {themeCtrl.mode},
                  onSelectionChanged: (s) => themeCtrl.setMode(s.first),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppTokens.s12),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: AppTokens.s16, vertical: AppTokens.s8),
            child: Column(
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _pushAlerts,
                  onChanged: _togglePush,
                  title: const Text('Emergency Notification Alerts'),
                  subtitle: const Text('Receive dispatch & status updates'),
                ),
                const Divider(height: 1),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.location_on_outlined),
                  title: const Text('Device Location Services'),
                  subtitle: const Text('Open Android GPS settings'),
                  trailing: const Icon(Icons.open_in_new, size: 18),
                  onTap: () => loc.openLocationSettings(),
                ),
                const Divider(height: 1),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.admin_panel_settings_outlined),
                  title: const Text('App Permissions & Battery'),
                  subtitle: const Text('Allow location & disable battery restrictions'),
                  trailing: const Icon(Icons.open_in_new, size: 18),
                  onTap: () => loc.openAppSettings(),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppTokens.s12),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('About & Academic Disclaimer', style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 8),
                const Text(AppConfig.academicDisclaimer, style: TextStyle(fontSize: 13)),
                const SizedBox(height: 8),
                const Text(
                  'Mapping: OpenStreetMap + Overpass API + OSRM Demo (Zero API Keys Required).',
                  style: TextStyle(fontSize: 12, color: AppTokens.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppTokens.s12),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Backend Server URL', style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 8),
                TextField(
                  controller: _serverCtrl,
                  decoration: const InputDecoration(
                    labelText: 'API Base URL',
                    hintText: 'http://10.84.63.149:8000/api/v1',
                  ),
                ),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: _saveServerUrl,
                  child: const Text('Update Server URL'),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppTokens.s24),
          OutlinedButton.icon(
            icon: const Icon(Icons.logout, color: AppTokens.emergency),
            label: const Text('Sign Out', style: TextStyle(color: AppTokens.emergency)),
            onPressed: () async {
              context.read<SosProvider>().clearSessionState();
              await auth.logout();
              if (context.mounted) {
                context.go('/login');
              }
            },
          ),
        ],
      ),
    );
  }
}
