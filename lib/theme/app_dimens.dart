import 'package:flutter/material.dart';

/// Shape tokens aligned to the GARAGI reference (soft rounded automotive UI).
class AppDimens {
  static const double radiusCard = 16;
  static const double radiusTile = 16;
  static const double radiusInput = 14;
  static const double radiusButton = 14;
  static const double radiusBadge = 8;
  static const double radiusFAB = 16;
  static const double radiusSheet = 24;
  static const double paddingScreen = 16;
  static const double paddingCard = 16;
  static const double buttonHeight = 52;

  /// Soft lift under white cards (premium mock).
  static List<BoxShadow> cardShadow(Color color) => [
    BoxShadow(
      color: color.withValues(alpha: 0.06),
      blurRadius: 20,
      offset: const Offset(0, 6),
    ),
    BoxShadow(
      color: color.withValues(alpha: 0.03),
      blurRadius: 4,
      offset: const Offset(0, 1),
    ),
  ];

  static List<BoxShadow> accentGlow(Color color) => [
    BoxShadow(
      color: color.withValues(alpha: 0.18),
      blurRadius: 18,
      offset: const Offset(0, 6),
    ),
  ];
}
