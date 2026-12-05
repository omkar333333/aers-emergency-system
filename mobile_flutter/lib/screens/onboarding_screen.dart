import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/config/app_config.dart';
import '../core/theme/app_tokens.dart';
import '../widgets/design_components.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _pageCtrl = PageController();
  int _page = 0;
  bool _consentLocation = true;

  static const _slides = [
    (
      icon: Icons.sos_rounded,
      title: 'Instant Offline-Resilient SOS',
      body: 'Trigger an emergency alert in one tap. If network drops, requests stay safely queued with automatic exponential-backoff retry.',
    ),
    (
      icon: Icons.map_outlined,
      title: 'Zero-Key OpenStreetMap & GPS',
      body: 'Real device GPS coordinates with accuracy feedback, OpenStreetMap tiles, and nearby hospitals, police, and fire stations.',
    ),
    (
      icon: Icons.route_outlined,
      title: 'Live Responder Tracking',
      body: 'Verified nearby responders are matched spatially via PostGIS and tracked live with OSRM route distance and ETA.',
    ),
    (
      icon: Icons.verified_user_outlined,
      title: 'Privacy, Consent & 112 Fallback',
      body: 'Location sharing requires your consent. This is an academic demonstration system—always dial 112 in real emergencies in India.',
    ),
  ];

  Future<void> _finish() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('ers_onboarded', true);
    await prefs.setBool('ers_initial_consent', _consentLocation);
    if (mounted) context.go('/login');
  }

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Emergency System Setup'),
        actions: [
          TextButton(onPressed: _finish, child: const Text('Skip')),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(AppTokens.s24),
        child: Column(
          children: [
            Expanded(
              child: PageView.builder(
                controller: _pageCtrl,
                itemCount: _slides.length,
                onPageChanged: (i) => setState(() => _page = i),
                itemBuilder: (_, idx) {
                  final s = _slides[idx];
                  return Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          color: AppTokens.accent.withValues(alpha: 0.10),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(s.icon, size: 56, color: idx == 0 ? AppTokens.emergency : AppTokens.accent),
                      ),
                      const SizedBox(height: 24),
                      Text(
                        s.title,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        s.body,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppTokens.textSecondary),
                      ),
                      if (idx == _slides.length - 1) ...[
                        const SizedBox(height: 20),
                        AppCard(
                          child: SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            value: _consentLocation,
                            onChanged: (v) => setState(() => _consentLocation = v),
                            title: const Text('Enable Emergency Location Consent'),
                            subtitle: const Text(AppConfig.academicDisclaimer, style: TextStyle(fontSize: 11)),
                          ),
                        ),
                      ],
                    ],
                  );
                },
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(
                _slides.length,
                (i) => Container(
                  width: i == _page ? 20 : 8,
                  height: 8,
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    color: i == _page ? AppTokens.accent : AppTokens.textSecondary.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () {
                if (_page < _slides.length - 1) {
                  _pageCtrl.nextPage(duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
                } else {
                  _finish();
                }
              },
              child: Text(_page < _slides.length - 1 ? 'Continue' : 'Get Started'),
            ),
          ],
        ),
      ),
    );
  }
}
