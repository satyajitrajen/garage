import 'package:flutter/material.dart';
import 'package:garage_manager/theme/app_fonts.dart';

import '../theme/app_dimens.dart';
import '../theme/app_palette.dart';
import '../theme/app_text.dart';

/// Soft white surface used by premium list/detail cards.
class PremiumCard extends StatelessWidget {
  const PremiumCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.margin,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final radius = BorderRadius.circular(AppDimens.radiusCard);
    // Shadow + border live on the outer box; the ink splash is clipped to the
    // rounded shape by the Material inside it (Ink + boxShadow paints a grey
    // rectangle behind the rounded corners).
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: radius,
        border: Border.all(color: palette.border.withValues(alpha: 0.85)),
        boxShadow: AppDimens.cardShadow(palette.textPrimary),
      ),
      child: onTap == null
          ? Padding(padding: padding, child: child)
          : Material(
              color: Colors.transparent,
              borderRadius: radius,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onTap,
                child: Padding(padding: padding, child: child),
              ),
            ),
    );
  }
}

/// Home top chrome: logo + shop + bell badge + avatar (mock).
class PremiumHomeHeader extends StatelessWidget {
  const PremiumHomeHeader({
    super.key,
    required this.shopName,
    required this.initial,
    this.notificationCount = 0,
    this.onBell,
    this.onAvatar,
    this.trailing,
  });

  final String shopName;
  final String initial;
  final int notificationCount;
  final VoidCallback? onBell;
  final VoidCallback? onAvatar;

  /// Optional compact widget before the bell (e.g. the trial pill).
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Row(
      children: [
        // App brand: NT logo + app name, with the garage underneath.
        Image.asset(
          'assets/images/logo.png',
          height: 34,
          fit: BoxFit.contain,
          semanticLabel: 'NT Garage',
          errorBuilder: (_, _, _) => const SizedBox(width: 34, height: 34),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'NT Garage',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppFonts.display(
                  fontSize: AppText.headline,
                  fontWeight: FontWeight.w800,
                  height: 1.1,
                ),
              ),
              Text(
                shopName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppFonts.body(
                  fontSize: AppText.label,
                  fontWeight: FontWeight.w600,
                  color: palette.textSecondary,
                ),
              ),
            ],
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: 8), trailing!],
        IconButton(
          tooltip: 'Notifications',
          onPressed: onBell,
          visualDensity: VisualDensity.compact,
          icon: Badge(
            isLabelVisible: notificationCount > 0,
            backgroundColor: palette.primary,
            label: Text(
              notificationCount > 9 ? '9+' : '$notificationCount',
              style: AppFonts.body(
                fontSize: 9,
                fontWeight: FontWeight.w700,
                color: Colors.white,
                height: 1,
              ),
            ),
            child: Icon(
              Icons.notifications_none_rounded,
              color: palette.textPrimary,
            ),
          ),
        ),
        const SizedBox(width: 2),
        InkWell(
          onTap: onAvatar,
          borderRadius: BorderRadius.circular(20),
          child: CircleAvatar(
            radius: 18,
            backgroundColor: const Color(0xFFFFD6E0),
            child: Text(
              initial,
              style: AppFonts.body(
                fontWeight: FontWeight.w800,
                color: palette.primary,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Welcome strip with red ribbon wash + SUV on the right (mock).
class PremiumWelcomeHero extends StatelessWidget {
  const PremiumWelcomeHero({
    super.key,
    required this.userName,
    this.subtitle = 'Keep your workshop running smoothly',
    this.assetPath = 'assets/images/hero_red_suv.jpg',
  });

  final String userName;
  final String subtitle;
  final String assetPath;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final firstName = userName.trim().split(RegExp(r'\s+')).first;
    return SizedBox(
      height: 96,
      child: Stack(
        children: [
          // The photo has its own light backdrop, so keep it inside the hero
          // (no negative offsets), round it, and fade its left edge into the
          // page so it doesn't read as a pasted rectangle.
          Positioned(
            right: 0,
            top: 4,
            bottom: 4,
            width: 150,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (rect) => const LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [Colors.transparent, Colors.black],
                  stops: [0.0, 0.35],
                ).createShader(rect),
                child: Image.asset(
                  assetPath,
                  fit: BoxFit.cover,
                  alignment: Alignment.center,
                  errorBuilder: (_, error, stackTrace) => Align(
                    alignment: Alignment.centerRight,
                    child: Icon(
                      Icons.directions_car_filled_rounded,
                      size: 96,
                      color: palette.primary.withValues(alpha: 0.28),
                    ),
                  ),
                ),
              ),
            ),
          ),
          // One greeting line + subtitle: the shop name is already in the
          // header, so the hero stays short and Start work sits higher.
          Padding(
            padding: const EdgeInsets.only(right: 130),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${greetingForNow().replaceAll('!', '')}, $firstName',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.display(
                    fontSize: AppText.headline,
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.body(
                    fontSize: AppText.label,
                    color: palette.textMuted,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Compact money / KPI tile from the premium mock (icon + label + value).
class PremiumStatTile extends StatelessWidget {
  const PremiumStatTile({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    this.valueColor,
    this.onTap,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final Color? valueColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Expanded(
      child: PremiumCard(
        onTap: onTap,
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(8),
              ),
              alignment: Alignment.center,
              child: Icon(icon, size: 16, color: iconColor),
            ),
            const SizedBox(height: 10),
            // One line so a row of tiles always lines up.
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppFonts.body(
                fontSize: AppText.label,
                color: palette.textSecondary,
                fontWeight: FontWeight.w500,
                height: 1.2,
              ),
            ),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: AppFonts.figure(
                  fontSize: AppText.title,
                  color: valueColor ?? palette.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Orange “₹959 due” chip from Customers / Bills mock.
class DueAmountChip extends StatelessWidget {
  const DueAmountChip(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF1E0),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: AppFonts.body(
          fontSize: AppText.label,
          fontWeight: FontWeight.w700,
          color: palette.pending,
        ),
      ),
    );
  }
}

/// Rounded vehicle thumbnail used on Jobs cards.
class VehicleThumb extends StatelessWidget {
  const VehicleThumb({super.key, this.size = 56});

  final double size;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    // Icon tile (same as the Home "In the workshop" rows); the stock photo
    // cropped to a pink box with a black bar at this size.
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: palette.primary.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(
        Icons.directions_car_filled_rounded,
        color: palette.primary,
        size: size * 0.45,
      ),
    );
  }
}

/// Kept for Profile / other screens that still use a full hero wash.
class PremiumHeroBanner extends StatelessWidget {
  const PremiumHeroBanner({
    super.key,
    required this.child,
    this.height = 156,
    this.assetPath,
  });

  final Widget child;
  final double height;
  final String? assetPath;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppDimens.radiusCard),
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xFFE31E24),
                    Color(0xFFB9141A),
                    Color(0xFF1A1A1A),
                  ],
                  stops: [0.0, 0.55, 1.0],
                ),
              ),
            ),
            if (assetPath != null)
              Opacity(
                opacity: 0.28,
                child: Image.asset(
                  assetPath!,
                  fit: BoxFit.cover,
                  errorBuilder: (_, error, stackTrace) =>
                      const SizedBox.shrink(),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
              child: child,
            ),
          ],
        ),
      ),
    );
  }
}

String greetingForNow([DateTime? now]) {
  final h = (now ?? DateTime.now()).hour;
  if (h < 12) return 'Good morning!';
  if (h < 17) return 'Good afternoon!';
  return 'Good evening!';
}
