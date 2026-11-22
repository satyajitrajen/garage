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
    final card = Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(AppDimens.radiusCard),
        border: Border.all(color: palette.border.withValues(alpha: 0.85)),
        boxShadow: AppDimens.cardShadow(palette.textPrimary),
      ),
      child: child,
    );
    if (onTap == null) return card;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppDimens.radiusCard),
        child: card,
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
  });

  final String shopName;
  final String initial;
  final int notificationCount;
  final VoidCallback? onBell;
  final VoidCallback? onAvatar;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Row(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: palette.primary,
            borderRadius: BorderRadius.circular(12),
          ),
          alignment: Alignment.center,
          child: Text(
            'N',
            style: AppFonts.display(
              fontSize: AppText.title,
              fontWeight: FontWeight.w800,
              color: palette.onPrimary,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            shopName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppFonts.display(
              fontSize: AppText.title,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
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
    return SizedBox(
      height: 132,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            right: -4,
            top: 0,
            bottom: 0,
            width: 190,
            child: CustomPaint(painter: _RedRibbonPainter(palette.primary)),
          ),
          Positioned(
            right: -36,
            top: 4,
            bottom: -8,
            width: 220,
            child: Image.asset(
              assetPath,
              fit: BoxFit.contain,
              alignment: Alignment.centerRight,
              errorBuilder: (_, error, stackTrace) => Align(
                alignment: Alignment.centerRight,
                child: Icon(
                  Icons.directions_car_filled_rounded,
                  size: 120,
                  color: palette.primary.withValues(alpha: 0.28),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 128, top: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Welcome back,',
                  style: AppFonts.body(
                    fontSize: AppText.body,
                    color: palette.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  userName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.display(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: palette.textPrimary,
                    height: 1.15,
                  ),
                ),
                const SizedBox(height: 6),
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

class _RedRibbonPainter extends CustomPainter {
  _RedRibbonPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..style = PaintingStyle.fill;

    paint.color = color.withValues(alpha: 0.16);
    final back = Path()
      ..moveTo(size.width * 0.18, 0)
      ..cubicTo(
        size.width * 0.42,
        size.height * 0.08,
        size.width * 0.55,
        size.height * 0.35,
        size.width * 0.48,
        size.height * 0.58,
      )
      ..cubicTo(
        size.width * 0.40,
        size.height * 0.82,
        size.width * 0.62,
        size.height * 0.95,
        size.width,
        size.height,
      )
      ..lineTo(size.width, 0)
      ..close();
    canvas.drawPath(back, paint);

    paint.color = color.withValues(alpha: 0.28);
    final mid = Path()
      ..moveTo(size.width * 0.38, 0)
      ..cubicTo(
        size.width * 0.58,
        size.height * 0.12,
        size.width * 0.70,
        size.height * 0.38,
        size.width * 0.62,
        size.height * 0.62,
      )
      ..cubicTo(
        size.width * 0.54,
        size.height * 0.86,
        size.width * 0.78,
        size.height,
        size.width,
        size.height,
      )
      ..lineTo(size.width, 0)
      ..close();
    canvas.drawPath(mid, paint);

    paint.color = color.withValues(alpha: 0.42);
    final front = Path()
      ..moveTo(size.width * 0.58, 0)
      ..cubicTo(
        size.width * 0.74,
        size.height * 0.18,
        size.width * 0.86,
        size.height * 0.42,
        size.width * 0.78,
        size.height * 0.68,
      )
      ..cubicTo(
        size.width * 0.72,
        size.height * 0.88,
        size.width * 0.90,
        size.height,
        size.width,
        size.height,
      )
      ..lineTo(size.width, 0)
      ..close();
    canvas.drawPath(front, paint);
  }

  @override
  bool shouldRepaint(covariant _RedRibbonPainter oldDelegate) =>
      oldDelegate.color != color;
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
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Ink(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
            decoration: BoxDecoration(
              color: palette.card,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: palette.border),
              boxShadow: AppDimens.cardShadow(palette.textPrimary),
            ),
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
                Text(
                  label,
                  maxLines: 2,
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
                    style: AppFonts.display(
                      fontSize: AppText.title,
                      fontWeight: FontWeight.w800,
                      color: valueColor ?? palette.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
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
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: size,
        height: size,
        child: Image.asset(
          'assets/images/vehicle_thumb_placeholder.jpg',
          fit: BoxFit.cover,
          errorBuilder: (_, error, stackTrace) => ColoredBox(
            color: palette.cardAlt,
            child: Icon(
              Icons.directions_car_filled_rounded,
              color: palette.primary,
              size: size * 0.45,
            ),
          ),
        ),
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
  if (h < 12) return 'Good Morning!';
  if (h < 17) return 'Good Afternoon!';
  return 'Good Evening!';
}
