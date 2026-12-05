import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../core/config/app_config.dart';
import '../core/theme/app_tokens.dart';

class AppCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? borderColor;

  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppTokens.s16),
    this.onTap,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final defaultBorder = isDark ? AppTokens.borderDark : AppTokens.borderLight;

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.r16),
        side: BorderSide(color: borderColor ?? defaultBorder, width: 1),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTokens.r16),
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

class StatusPill extends StatelessWidget {
  final String label;
  final Color color;

  const StatusPill({super.key, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class UserAvatar extends StatelessWidget {
  final String fullName;
  final String? profileImageUrl;
  final double radius;
  final VoidCallback? onTap;

  const UserAvatar({
    super.key,
    required this.fullName,
    this.profileImageUrl,
    this.radius = 22,
    this.onTap,
  });

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return 'U';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final resolved = AppConfig.resolveMediaUrl(profileImageUrl);
    final accent = Theme.of(context).colorScheme.primary;
    final avatar = CircleAvatar(
      radius: radius,
      backgroundColor: accent.withValues(alpha: 0.16),
      child: resolved == null
          ? Text(
              _initials(fullName),
              style: TextStyle(
                color: accent,
                fontWeight: FontWeight.w700,
                fontSize: radius * 0.65,
              ),
            )
          : ClipOval(
              child: CachedNetworkImage(
                imageUrl: resolved,
                width: radius * 2,
                height: radius * 2,
                fit: BoxFit.cover,
                placeholder: (_, __) => const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                errorWidget: (_, __, ___) => Text(
                  _initials(fullName),
                  style: TextStyle(color: accent, fontWeight: FontWeight.w700),
                ),
              ),
            ),
    );

    if (onTap == null) return avatar;
    return GestureDetector(onTap: onTap, child: avatar);
  }
}

/// Unified floating map capsule (+ / - / GPS) styled for Warm Cream & Emerald Noir.
class MapControlCapsule extends StatelessWidget {
  final VoidCallback onZoomIn;
  final VoidCallback onZoomOut;
  final VoidCallback onRecenter;

  const MapControlCapsule({
    super.key,
    required this.onZoomIn,
    required this.onZoomOut,
    required this.onRecenter,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark ? AppTokens.surfaceDark : AppTokens.surfaceLight;
    final border = isDark ? AppTokens.borderDark : AppTokens.borderLight;
    final iconColor = Theme.of(context).colorScheme.onSurface;

    return Container(
      decoration: BoxDecoration(
        color: surface.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(AppTokens.r12),
        border: Border.all(color: border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            icon: Icon(Icons.add, size: 20, color: iconColor),
            onPressed: onZoomIn,
            constraints: const BoxConstraints.tightFor(width: 42, height: 40),
          ),
          Container(width: 26, height: 1, color: border),
          IconButton(
            icon: Icon(Icons.remove, size: 20, color: iconColor),
            onPressed: onZoomOut,
            constraints: const BoxConstraints.tightFor(width: 42, height: 40),
          ),
          Container(width: 26, height: 1, color: border),
          IconButton(
            icon: Icon(Icons.my_location, size: 19, color: Theme.of(context).colorScheme.primary),
            onPressed: onRecenter,
            constraints: const BoxConstraints.tightFor(width: 42, height: 40),
          ),
        ],
      ),
    );
  }
}

/// Tints OpenStreetMap tiles to a sleek dark emerald-slate palette in Dark Mode.
Widget emeraldDarkTileBuilder(BuildContext context, Widget tileWidget, dynamic tile) {
  if (Theme.of(context).brightness != Brightness.dark) return tileWidget;
  return ColorFiltered(
    colorFilter: const ColorFilter.matrix(<double>[
      -0.88, 0, 0, 0, 232,
      0, -0.78, 0, 0, 238,
      0, 0, -0.82, 0, 235,
      0, 0, 0, 1, 0,
    ]),
    child: tileWidget,
  );
}
