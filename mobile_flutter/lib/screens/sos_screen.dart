import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/config/app_config.dart';
import '../core/location/location_service.dart';
import '../core/theme/app_tokens.dart';
import '../models/models.dart';
import '../state/sos_provider.dart';
import '../widgets/design_components.dart';

class SosScreen extends StatefulWidget {
  final EmergencyCategory? initialCategory;

  const SosScreen({super.key, this.initialCategory});

  @override
  State<SosScreen> createState() => _SosScreenState();
}

class _SosScreenState extends State<SosScreen> {
  late EmergencyCategory _selectedCategory;
  final _descCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _selectedCategory = widget.initialCategory ?? EmergencyCategory.medical;
  }

  @override
  void dispose() {
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _dial112() async {
    final uri = Uri(scheme: 'tel', path: AppConfig.indiaEmergencyNumber);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  Color _stateColor(SosDeliveryState st) {
    switch (st) {
      case SosDeliveryState.pending:
        return Colors.grey;
      case SosDeliveryState.submitting:
        return Colors.blue;
      case SosDeliveryState.queuedOffline:
        return Colors.orange;
      case SosDeliveryState.delivered:
        return Colors.green;
      case SosDeliveryState.failed:
        return Colors.red;
    }
  }

  String _stateLabel(SosDeliveryState st) {
    switch (st) {
      case SosDeliveryState.pending:
        return 'READY / PENDING (LOCAL ONLY)';
      case SosDeliveryState.submitting:
        return 'SUBMITTING TO BACKEND...';
      case SosDeliveryState.queuedOffline:
        return 'QUEUED OFFLINE (NOT YET CONFIRMED BY SERVER)';
      case SosDeliveryState.delivered:
        return 'CONFIRMED DELIVERED BY BACKEND';
      case SosDeliveryState.failed:
        return 'ACTION REQUIRED / DELIVERY FAILED';
    }
  }

  @override
  Widget build(BuildContext context) {
    final sos = context.watch<SosProvider>();
    final locIssue = sos.lastLocation?.issue;

    return Scaffold(
      appBar: AppBar(title: const Text('SOS Dispatch')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: ListView(
          children: [
            Chip(
              backgroundColor: _stateColor(sos.deliveryState).withValues(alpha: 0.15),
              label: Text(
                'Delivery State: ${_stateLabel(sos.deliveryState)}',
                style: TextStyle(color: _stateColor(sos.deliveryState), fontWeight: FontWeight.bold),
              ),
            ),
            if (sos.lastLocation?.hasFix == true) ...[
              const SizedBox(height: 6),
              Text(
                'GPS: (${sos.lastLocation!.latitude!.toStringAsFixed(5)}, '
                '${sos.lastLocation!.longitude!.toStringAsFixed(5)}) '
                '• Accuracy ±${(sos.lastLocation!.accuracyMeters ?? 0).toStringAsFixed(0)}m',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 12),
            DropdownButtonFormField<EmergencyCategory>(
              initialValue: _selectedCategory,
              decoration: const InputDecoration(
                labelText: 'Emergency Category',
                border: OutlineInputBorder(),
              ),
              items: EmergencyCategory.values
                  .map((c) => DropdownMenuItem(value: c, child: Text(c.label)))
                  .toList(),
              onChanged: (v) => setState(() => _selectedCategory = v ?? EmergencyCategory.other),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _descCtrl,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Situation Details (Optional — never delays SOS)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 18),
            SizedBox(
              height: 120,
              child: FilledButton(
                style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD32F2F)),
                onPressed: sos.deliveryState == SosDeliveryState.submitting
                    ? null
                    : () {
                        HapticFeedback.heavyImpact();
                        sos.triggerSos(
                          category: _selectedCategory,
                          description: _descCtrl.text,
                        );
                      },
                child: sos.deliveryState == SosDeliveryState.submitting
                    ? const Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          CircularProgressIndicator(color: Colors.white),
                          SizedBox(height: 8),
                          Text('CAPTURING GPS & SENDING SOS...'),
                        ],
                      )
                    : const Text(
                        'SEND SOS ALERT NOW',
                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                      ),
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              icon: const Icon(Icons.phone, color: Colors.red),
              label: const Text('Call 112 (Manual India Emergency Fallback)'),
              onPressed: _dial112,
            ),
            if (locIssue == LocationCaptureIssue.gpsDisabled) ...[
              const SizedBox(height: 8),
              FilledButton.tonalIcon(
                icon: const Icon(Icons.location_on),
                label: const Text('Enable GPS in Location Settings'),
                onPressed: () => sos.locationService.openLocationSettings(),
              ),
            ] else if (locIssue == LocationCaptureIssue.permissionDenied ||
                locIssue == LocationCaptureIssue.permissionPermanentlyDenied) ...[
              const SizedBox(height: 8),
              FilledButton.tonalIcon(
                icon: const Icon(Icons.settings),
                label: const Text('Grant Location Permission in Settings'),
                onPressed: () => sos.locationService.openAppSettings(),
              ),
            ],
            if (sos.errorMessage != null) ...[
              const SizedBox(height: 12),
              AppCard(
                borderColor: AppTokens.emergency.withValues(alpha: 0.45),
                child: Text(sos.errorMessage!, style: const TextStyle(color: AppTokens.emergency)),
              ),
            ],
            for (final w in sos.statusWarnings) ...[
              const SizedBox(height: 8),
              AppCard(
                borderColor: AppTokens.warning.withValues(alpha: 0.45),
                padding: const EdgeInsets.all(12),
                child: Text('Warning: $w', style: const TextStyle(fontSize: 12)),
              ),
            ],
            if (sos.activeIncident != null && sos.deliveryState == SosDeliveryState.delivered) ...[
              const SizedBox(height: 12),
              AppCard(
                borderColor: AppTokens.success.withValues(alpha: 0.45),
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('Incident ID: ${sos.activeIncident!.id}'),
                  subtitle: Text(
                    'Status: ${sos.activeIncident!.status} • Severity: ${sos.activeIncident!.severity}',
                  ),
                  trailing: FilledButton(
                    onPressed: () => context.push('/tracking'),
                    child: const Text('LIVE MAP'),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
