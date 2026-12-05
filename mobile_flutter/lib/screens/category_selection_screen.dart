import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/theme/app_tokens.dart';
import '../models/models.dart';
import '../widgets/design_components.dart';

class CategorySelectionScreen extends StatelessWidget {
  const CategorySelectionScreen({super.key});

  IconData _iconFor(EmergencyCategory cat) {
    switch (cat) {
      case EmergencyCategory.medical:
        return Icons.medical_services_outlined;
      case EmergencyCategory.accident:
        return Icons.car_crash_outlined;
      case EmergencyCategory.fire:
        return Icons.local_fire_department_outlined;
      case EmergencyCategory.personalSafety:
        return Icons.shield_outlined;
      case EmergencyCategory.naturalDisaster:
        return Icons.flood_outlined;
      case EmergencyCategory.other:
        return Icons.emergency_share_outlined;
    }
  }

  String _subtitleFor(EmergencyCategory cat) {
    switch (cat) {
      case EmergencyCategory.medical:
        return 'Cardiac, trauma, stroke, breathing';
      case EmergencyCategory.accident:
        return 'Road crash, collision, trapped';
      case EmergencyCategory.fire:
        return 'Building fire, gas leak, smoke';
      case EmergencyCategory.personalSafety:
        return 'Assault, threat, stalking';
      case EmergencyCategory.naturalDisaster:
        return 'Flood, collapse, cyclone';
      case EmergencyCategory.other:
        return 'Urgent general assistance';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Emergency Categories')),
      body: GridView.count(
        padding: const EdgeInsets.all(AppTokens.s16),
        crossAxisCount: 2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 1.05,
        children: EmergencyCategory.values.map((cat) {
          return AppCard(
            onTap: () => context.push('/sos', extra: cat),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(_iconFor(cat), size: 32, color: AppTokens.emergency),
                const SizedBox(height: 12),
                Text(cat.label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                const SizedBox(height: 4),
                Text(
                  _subtitleFor(cat),
                  style: const TextStyle(fontSize: 11, color: AppTokens.textSecondary),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }
}
