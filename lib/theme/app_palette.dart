import 'package:flutter/material.dart';

import '../models/expense.dart';

class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.background,
    required this.surface,
    required this.card,
    required this.cardAlt,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.border,
    required this.divider,
    required this.primary,
    required this.primaryLight,
    required this.primaryDark,
    required this.accent,
    required this.onPrimary,
    required this.paid,
    required this.partial,
    required this.pending,
    required this.inProgress,
    required this.received,
    required this.ready,
    required this.inspection,
    required this.delivered,
    required this.cancelled,
    required this.present,
    required this.halfDay,
    required this.absent,
    required this.leave,
    required this.badgeRedBg,
    required this.badgeRedIcon,
    required this.badgeOrangeBg,
    required this.badgeOrangeIcon,
    required this.badgePurpleBg,
    required this.badgePurpleIcon,
    required this.badgeGreenBg,
    required this.badgeGreenIcon,
    required this.badgeBlueBg,
    required this.badgeBlueIcon,
    required this.paperBg,
    required this.paperHeaderBg,
    required this.bannerGradient,
    required this.cardGradient,
    required this.brandGradient,
    required this.categoryColors,
    required this.chipUnselectedBorder,
    required this.chipUnselectedText,
  });

  final Color background, surface, card, cardAlt;
  final Color textPrimary, textSecondary, textMuted;
  final Color border, divider;
  final Color primary, primaryLight, primaryDark, accent, onPrimary;
  final Color paid, partial, pending, inProgress;
  final Color received, ready, delivered, cancelled;

  /// Job status colour for "Inspection" (was the near-black accent, which
  /// read as a disabled grey chip).
  final Color inspection;
  final Color present, halfDay, absent, leave;
  final Color badgeRedBg, badgeRedIcon;
  final Color badgeOrangeBg, badgeOrangeIcon;
  final Color badgePurpleBg, badgePurpleIcon;
  final Color badgeGreenBg, badgeGreenIcon;
  final Color badgeBlueBg, badgeBlueIcon;
  final Color paperBg, paperHeaderBg;
  final List<Color> bannerGradient, cardGradient, brandGradient;
  final Map<ExpenseCategory, Color> categoryColors;

  /// Unselected service-chip colors (Transit Red "Book a Service" card).
  final Color chipUnselectedBorder, chipUnselectedText;

  // Premium mock: soft canvas, white cards, Transit Red #E31E24.
  static const light = AppPalette(
    background: Color(0xFFF6F6F7),
    surface: Color(0xFFFFFFFF),
    card: Color(0xFFFFFFFF),
    cardAlt: Color(0xFFF0F0F1),
    textPrimary: Color(0xFF1A1A1A),
    textSecondary: Color(0xFF6B6B6B),
    textMuted: Color(0xFF9A9A9A),
    border: Color(0xFFE8E8E8),
    divider: Color(0xFFEEEEEE),
    primary: Color(0xFFE31E24),
    primaryLight: Color(0xFFFDECEC),
    primaryDark: Color(0xFFC41820),
    accent: Color(0xFF1A1A1A),
    onPrimary: Color(0xFFFFFFFF),
    paid: Color(0xFF25A75B),
    partial: Color(0xFFF59E0B),
    pending: Color(0xFFF59E0B),
    inProgress: Color(0xFF2563EB),
    received: Color(0xFF6B6B6B),
    ready: Color(0xFF0D9488),
    inspection: Color(0xFF7C3AED),
    delivered: Color(0xFF6B6B6B),
    cancelled: Color(0xFF9A9A9A),
    present: Color(0xFF25A75B),
    halfDay: Color(0xFFF59E0B),
    absent: Color(0xFFDC2626),
    leave: Color(0xFF9A9A9A),
    badgeRedBg: Color(0xFFFDECEC),
    badgeRedIcon: Color(0xFFE31E24),
    badgeOrangeBg: Color(0xFFFFF4E5),
    badgeOrangeIcon: Color(0xFFB45309),
    badgePurpleBg: Color(0xFFF3F3F3),
    badgePurpleIcon: Color(0xFF6B6B6B),
    badgeGreenBg: Color(0xFFE7F6EE),
    badgeGreenIcon: Color(0xFF1E7E46),
    badgeBlueBg: Color(0xFFE8F1FD),
    badgeBlueIcon: Color(0xFF1D4ED8),
    paperBg: Color(0xFFFFFFFF),
    paperHeaderBg: Color(0xFFF3F3F3),
    bannerGradient: [Color(0xFF1A1A1A), Color(0xFF111111)],
    cardGradient: [Color(0xFFFFFFFF), Color(0xFFF3F3F3)],
    brandGradient: [Color(0xFFE31E24), Color(0xFFC41820)],
    chipUnselectedBorder: Color(0xFFE0E0E0),
    chipUnselectedText: Color(0xFF1A1A1A),
    // Expense categories are told apart by icon and label; colour adds noise.
    categoryColors: {
      ExpenseCategory.rent: Color(0xFF656565),
      ExpenseCategory.electricityUtilities: Color(0xFF656565),
      ExpenseCategory.internetPhone: Color(0xFF656565),
      ExpenseCategory.toolsEquipment: Color(0xFF656565),
      ExpenseCategory.consumables: Color(0xFF656565),
      ExpenseCategory.partsStock: Color(0xFF656565),
      ExpenseCategory.staffFood: Color(0xFF656565),
      ExpenseCategory.fuelGenerator: Color(0xFF656565),
      ExpenseCategory.miscellaneous: Color(0xFF656565),
    },
  );

  static const dark = AppPalette(
    background: Color(0xFF0F1117),
    surface: Color(0xFF161922),
    card: Color(0xFF161922),
    cardAlt: Color(0xFF1A1E28),
    textPrimary: Color(0xFFF1F2F6),
    textSecondary: Color(0xFF9CA3AF),
    textMuted: Color(0xFF5F687A),
    border: Color(0xFF2A2F3A),
    divider: Color(0xFF262B36),
    primary: Color(0xFFE31E24),
    primaryLight: Color(0x20E31E24),
    primaryDark: Color(0xFFC41820),
    accent: Color(0xFFE5E7EB),
    onPrimary: Color(0xFFFFFFFF),
    paid: Color(0xFF4ADE80),
    partial: Color(0xFFFBBF24),
    pending: Color(0xFFFBBF24),
    inProgress: Color(0xFF60A5FA),
    received: Color(0xFF9CA3AF),
    ready: Color(0xFF2DD4BF),
    inspection: Color(0xFFA78BFA),
    delivered: Color(0xFF9CA3AF),
    cancelled: Color(0xFF71717A),
    present: Color(0xFF4ADE80),
    halfDay: Color(0xFFFBBF24),
    absent: Color(0xFFF87171),
    leave: Color(0xFF9CA3AF),
    badgeRedBg: Color(0x1AFFFFFF),
    badgeRedIcon: Color(0xFFF87171),
    badgeOrangeBg: Color(0x1AFFFFFF),
    badgeOrangeIcon: Color(0xFFFBBF24),
    badgePurpleBg: Color(0x1AFFFFFF),
    badgePurpleIcon: Color(0xFFA78BFA),
    badgeGreenBg: Color(0x0A25A75B),
    badgeGreenIcon: Color(0xFF34D399),
    badgeBlueBg: Color(0x0A60A5FA),
    badgeBlueIcon: Color(0xFF60A5FA),
    paperBg: Color(0xFF161922),
    paperHeaderBg: Color(0xFF1A1E28),
    bannerGradient: [Color(0xFF111111), Color(0xFF0A0A0A)],
    cardGradient: [Color(0xFF161922), Color(0xFF14161E)],
    brandGradient: [Color(0xFFE31E24), Color(0xFFC41820)],
    chipUnselectedBorder: Color(0xFF3B3B3B),
    chipUnselectedText: Color(0xFFC7C7C7),
    categoryColors: {
      ExpenseCategory.rent: Color(0xFF9CA3AF),
      ExpenseCategory.electricityUtilities: Color(0xFF9CA3AF),
      ExpenseCategory.internetPhone: Color(0xFF9CA3AF),
      ExpenseCategory.toolsEquipment: Color(0xFF9CA3AF),
      ExpenseCategory.consumables: Color(0xFF9CA3AF),
      ExpenseCategory.partsStock: Color(0xFF9CA3AF),
      ExpenseCategory.staffFood: Color(0xFF9CA3AF),
      ExpenseCategory.fuelGenerator: Color(0xFF9CA3AF),
      ExpenseCategory.miscellaneous: Color(0xFF9CA3AF),
    },
  );

  @override
  AppPalette copyWith() => this;

  @override
  AppPalette lerp(AppPalette? other, double t) =>
      t < 0.5 ? this : (other ?? this);
}

extension AppPaletteContext on BuildContext {
  AppPalette get palette => Theme.of(this).extension<AppPalette>()!;
}
