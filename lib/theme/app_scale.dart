import 'package:flutter/material.dart';

/// Responsive type scale for [AppText] tokens (authored for ~390-wide phones).
///
/// Applied once via [MaterialApp.builder] as a [TextScaler], so every
/// `fontSize:` — theme, [AppFonts], and hardcoded tokens — scales together.
class AppScale {
  AppScale._();

  /// Logical width the type scale was designed against.
  static const double designWidth = 390;

  /// How much to enlarge/shrink type for this window/device.
  ///
  /// Phones track width closely; tablets/desktop get a modest bump and are
  /// clamped so wide macOS windows do not explode font sizes.
  static double deviceFactor(Size size) {
    final w = size.width;
    if (w <= 320) return 0.88;
    if (w <= 360) return 0.92;
    if (w < designWidth) {
      // 360 → 390: ease 0.92 → 1.0
      return 0.92 + (w - 360) / (designWidth - 360) * 0.08;
    }
    if (w <= 430) return 1.0;
    // Keep desktop close to phone — Manrope already reads large optically.
    if (w <= 600) return 1.0;
    if (w <= 840) return 1.02;
    if (w <= 1200) return 1.04;
    return 1.06;
  }

  /// Combined device + system accessibility scale, clamped for layout safety.
  static double combinedFactor(BuildContext context) {
    final mq = MediaQuery.of(context);
    final device = deviceFactor(mq.size);
    final system = mq.textScaler.scale(1);
    return (device * system).clamp(0.85, 1.45);
  }

  /// [MaterialApp.builder] wrapper — scales all text from design tokens.
  static Widget wrap(BuildContext context, Widget? child) {
    if (child == null) return const SizedBox.shrink();
    final mq = MediaQuery.of(context);
    return MediaQuery(
      data: mq.copyWith(textScaler: TextScaler.linear(combinedFactor(context))),
      child: child,
    );
  }
}
