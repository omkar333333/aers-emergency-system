import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/config/app_config.dart';
import '../core/location/location_service.dart';
import '../core/theme/app_tokens.dart';
import '../models/models.dart';
import '../state/auth_provider.dart';
import '../state/sos_provider.dart';
import '../widgets/design_components.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  LocationCaptureResult? _gps;
  List<IncidentModel> _recent = [];
  int _navIndex = 0;

  @override
  void initState() {
    super.initState();
    _loadDashboard();
  }

  Future<void> _loadDashboard() async {
    final api = context.read<AuthProvider>().apiClient;
    final locSvc = LocationService();
    final quick = await locSvc.getImmediateLastKnown();
    if (quick != null && mounted) setState(() => _gps = quick);

    await Future.wait([
      locSvc.captureRealLocation().then((loc) {
        if (mounted) setState(() => _gps = loc);
      }),
      api.request('GET', '/incidents').then((list) {
        if (mounted && list is List) {
          setState(() {
            _recent = list.take(3).map((e) => IncidentModel.fromJson(e as Map<String, dynamic>)).toList();
          });
        }
      }).catchError((_) {}),
    ]);
  }

  Future<void> _dial112() async {
    final uri = Uri(scheme: 'tel', path: AppConfig.indiaEmergencyNumber);
    if (await canLaunchUrl(uri)) await launchUrl(uri);
  }

  IconData _catIcon(EmergencyCategory cat) {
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

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().currentUser;
    final sos = context.watch<SosProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final heroColor = isDark ? AppTokens.surfaceDark : AppTokens.primary;
    final heroBorder = isDark ? AppTokens.borderDark : AppTokens.primary;
    final gpsLocked = _gps?.hasFix == true;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            UserAvatar(
              fullName: user?.fullName ?? 'User',
              profileImageUrl: user?.profileImageUrl,
              radius: 18,
              onTap: () => context.push('/profile'),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Hello, ${(user?.fullName ?? 'Citizen').split(' ').first}',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                  Row(
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: gpsLocked ? AppTokens.accentDark : AppTokens.warning,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        gpsLocked
                            ? 'GPS ±${(_gps!.accuracyMeters ?? 0).toStringAsFixed(0)}m'
                            : (_gps?.issue.name ?? 'Locating...'),
                        style: TextStyle(
                          fontSize: 11,
                          color: isDark ? AppTokens.textSecondaryDark : AppTokens.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.notifications_outlined),
            onPressed: () => context.push('/notifications'),
          ),
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => context.push('/settings'),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadDashboard,
        child: ListView(
          padding: const EdgeInsets.all(AppTokens.s16),
          children: [
            // Classy Emerald Noir / Forest Hero SOS Card
            Container(
              decoration: BoxDecoration(
                color: heroColor,
                borderRadius: BorderRadius.circular(AppTokens.r20),
                border: Border.all(color: heroBorder),
              ),
              padding: const EdgeInsets.all(AppTokens.s16),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          sos.demoMode ? 'DEMO MODE • ACADEMIC' : 'LIVE DISPATCH',
                          style: const TextStyle(
                            color: AppTokens.accentDark,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ),
                      InkWell(
                        onTap: _dial112,
                        borderRadius: BorderRadius.circular(999),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: AppTokens.emergency.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: AppTokens.emergency.withValues(alpha: 0.55)),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.call, size: 13, color: Colors.white),
                              SizedBox(width: 4),
                              Text(
                                'CALL 112',
                                style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppTokens.s16),
                  GestureDetector(
                    onTap: () => context.push('/sos'),
                    child: Container(
                      width: 116,
                      height: 116,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppTokens.emergency.withValues(alpha: 0.16),
                        border: Border.all(color: AppTokens.emergency.withValues(alpha: 0.45), width: 2),
                      ),
                      alignment: Alignment.center,
                      child: Container(
                        width: 90,
                        height: 90,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppTokens.emergency,
                        ),
                        child: const Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.sos_rounded, color: Colors.white, size: 32),
                            Text(
                              'TRIGGER',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.0,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppTokens.s12),
                  const Text(
                    'Tap to send emergency SOS with real GPS',
                    style: TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                  const SizedBox(height: AppTokens.s8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text('Demo Mode', style: TextStyle(color: Colors.white60, fontSize: 11)),
                      const SizedBox(width: 6),
                      Switch(
                        value: sos.demoMode,
                        activeThumbColor: AppTokens.accentDark,
                        onChanged: (v) => setState(() => sos.demoMode = v),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (sos.pendingQueue.isNotEmpty) ...[
              const SizedBox(height: AppTokens.s12),
              AppCard(
                borderColor: AppTokens.warning,
                child: Row(
                  children: [
                    const Icon(Icons.cloud_off_outlined, color: AppTokens.warning),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        '${sos.pendingQueue.length} SOS queued offline — auto-retrying',
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                    ),
                    TextButton(
                      onPressed: () => sos.flushPendingQueue(),
                      child: const Text('RETRY'),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: AppTokens.s24),
            Text(
              'QUICK DISPATCH',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.9,
                color: isDark ? AppTokens.textSecondaryDark : AppTokens.textSecondary,
              ),
            ),
            const SizedBox(height: AppTokens.s8),
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 3,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
              childAspectRatio: 1.25,
              children: EmergencyCategory.values.map((c) {
                return AppCard(
                  padding: const EdgeInsets.all(10),
                  onTap: () => context.push('/sos', extra: c),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(_catIcon(c), size: 22, color: AppTokens.emergency),
                      const SizedBox(height: 6),
                      Text(
                        c.label,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: AppTokens.s16),
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 2,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: 1.55,
              children: [
                _ActionTile(
                  icon: Icons.map_outlined,
                  title: 'OSM Map & Facilities',
                  subtitle: 'Hospitals, Police, Fire',
                  onTap: () => context.push('/maps'),
                ),
                _ActionTile(
                  icon: Icons.route_outlined,
                  title: 'Live Tracking',
                  subtitle: 'OSRM route & ETA',
                  onTap: () => context.push('/tracking'),
                ),
                _ActionTile(
                  icon: Icons.contacts_outlined,
                  title: 'Contacts',
                  subtitle: 'Trusted SOS circle',
                  onTap: () => context.push('/contacts'),
                ),
                if (user?.role == 'RESPONDER')
                  _ActionTile(
                    icon: Icons.local_hospital_outlined,
                    title: 'Responder Duty',
                    subtitle: 'Accept & navigate',
                    onTap: () => context.push('/responder'),
                  )
                else
                  _ActionTile(
                    icon: Icons.category_outlined,
                    title: 'All Categories',
                    subtitle: 'Detailed SOS report',
                    onTap: () => context.push('/categories'),
                  ),
              ],
            ),
            if (_recent.isNotEmpty) ...[
              const SizedBox(height: AppTokens.s24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'RECENT INCIDENTS',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.9,
                      color: isDark ? AppTokens.textSecondaryDark : AppTokens.textSecondary,
                    ),
                  ),
                  TextButton(onPressed: () => context.push('/history'), child: const Text('View All')),
                ],
              ),
              for (final inc in _recent) ...[
                AppCard(
                  onTap: () {
                    sos.activeIncident = inc;
                    context.push('/tracking');
                  },
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(inc.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                            Text(
                              inc.category.toUpperCase(),
                              style: TextStyle(
                                fontSize: 12,
                                color: isDark ? AppTokens.textSecondaryDark : AppTokens.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      StatusPill(
                        label: inc.status,
                        color: inc.status == 'resolved'
                            ? AppTokens.success
                            : Theme.of(context).colorScheme.primary,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppTokens.s8),
              ],
            ],
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _navIndex,
        onDestinationSelected: (i) async {
          if (i == 0) {
            setState(() => _navIndex = 0);
            return;
          }
          setState(() => _navIndex = i);
          switch (i) {
            case 1:
              await context.push('/maps');
              break;
            case 2:
              await context.push('/history');
              break;
            case 3:
              await context.push('/profile');
              break;
          }
          if (mounted) setState(() => _navIndex = 0);
        },
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.map_outlined), label: 'Map'),
          NavigationDestination(icon: Icon(Icons.history_outlined), label: 'History'),
          NavigationDestination(icon: Icon(Icons.person_outline), label: 'Profile'),
        ],
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _ActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: Theme.of(context).colorScheme.primary, size: 24),
          const Spacer(),
          Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
          Text(
            subtitle,
            style: TextStyle(
              fontSize: 11,
              color: isDark ? AppTokens.textSecondaryDark : AppTokens.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
