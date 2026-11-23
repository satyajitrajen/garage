import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app_dimens.dart';
import 'app_fonts.dart';
import 'app_palette.dart';
import 'app_text.dart';

class AppTheme {
  static ThemeData get lightTheme => _build(AppPalette.light, Brightness.light);

  static ThemeData get darkTheme => _build(AppPalette.dark, Brightness.dark);

  static ThemeData _build(AppPalette palette, Brightness brightness) {
    // Manrope for UI body and display/headline slots.
    final baseTextTheme = GoogleFonts.manropeTextTheme();
    final colorScheme = brightness == Brightness.light
        ? ColorScheme.light(
            primary: palette.primary,
            secondary: palette.primaryDark,
            surface: palette.surface,
            error: palette.absent,
            onPrimary: palette.onPrimary,
            onSecondary: Colors.white,
            onSurface: palette.textPrimary,
          )
        : ColorScheme.dark(
            primary: palette.primary,
            secondary: palette.primaryDark,
            surface: palette.surface,
            error: palette.absent,
            onPrimary: palette.onPrimary,
            onSecondary: Colors.white,
            onSurface: palette.textPrimary,
          );
    return ThemeData(
      useMaterial3: true,
      fontFamily: AppFonts.bodyFamily,
      extensions: [palette],
      brightness: brightness,
      primaryColor: palette.primary,
      scaffoldBackgroundColor: palette.background,
      colorScheme: colorScheme,
      textTheme: baseTextTheme.copyWith(
        headlineLarge: AppFonts.display(
          fontSize: AppText.display,
          fontWeight: FontWeight.w700,
          color: palette.textPrimary,
          letterSpacing: -0.5,
        ),
        headlineMedium: AppFonts.display(
          fontSize: AppText.headline,
          fontWeight: FontWeight.w700,
          color: palette.textPrimary,
          letterSpacing: -0.3,
        ),
        titleLarge: AppFonts.display(
          fontSize: AppText.title,
          fontWeight: FontWeight.w600,
          color: palette.textPrimary,
        ),
        titleMedium: baseTextTheme.titleMedium?.copyWith(
          fontSize: AppText.body,
          fontWeight: FontWeight.w600,
          color: palette.textPrimary,
        ),
        titleSmall: baseTextTheme.titleSmall?.copyWith(
          fontSize: AppText.caption,
          fontWeight: FontWeight.w600,
          color: palette.textPrimary,
        ),
        bodyLarge: baseTextTheme.bodyLarge?.copyWith(
          fontSize: AppText.body,
          fontWeight: FontWeight.w500,
          color: palette.textPrimary,
        ),
        // bodyMedium is the default style of every Text — keep Manrope primary.
        bodyMedium: baseTextTheme.bodyMedium?.copyWith(
          fontSize: AppText.caption,
          fontWeight: FontWeight.w400,
          color: palette.textPrimary,
        ),
        bodySmall: baseTextTheme.bodySmall?.copyWith(
          fontSize: AppText.label,
          fontWeight: FontWeight.w400,
          color: palette.textMuted,
        ),
        labelLarge: baseTextTheme.labelLarge?.copyWith(
          fontSize: AppText.caption,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.1,
        ),
        labelMedium: baseTextTheme.labelMedium?.copyWith(
          fontSize: AppText.label,
          fontWeight: FontWeight.w500,
        ),
        labelSmall: baseTextTheme.labelSmall?.copyWith(
          fontSize: AppText.micro,
          fontWeight: FontWeight.w500,
          letterSpacing: 0.3,
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: palette.background,
        foregroundColor: palette.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: AppFonts.display(
          fontSize: AppText.title,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
          color: palette.textPrimary,
        ),
        iconTheme: IconThemeData(color: palette.textPrimary),
      ),
      cardTheme: CardThemeData(
        color: palette.card,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppDimens.radiusCard),
          side: BorderSide(color: palette.border, width: 1),
        ),
        margin: EdgeInsets.zero,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: palette.cardAlt,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppDimens.radiusInput),
          borderSide: BorderSide.none,
        ),
        // Hairline border so fields read as fields on the grey background.
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppDimens.radiusInput),
          borderSide: BorderSide(color: palette.border),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppDimens.radiusInput),
          borderSide: BorderSide(color: palette.divider),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppDimens.radiusInput),
          borderSide: BorderSide(color: palette.primary, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppDimens.radiusInput),
          borderSide: BorderSide(color: palette.absent),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppDimens.radiusInput),
          borderSide: BorderSide(color: palette.absent, width: 1.5),
        ),
        errorStyle: AppFonts.body(
          color: palette.absent,
          fontSize: AppText.label,
          fontWeight: FontWeight.w500,
        ),
        // Brand red only while the field has focus (or an error); a filled,
        // idle field keeps a neutral label so forms don't turn all red.
        floatingLabelStyle: WidgetStateTextStyle.resolveWith(
          (states) => AppFonts.body(
            color: states.contains(WidgetState.error)
                ? palette.absent
                : states.contains(WidgetState.focused)
                ? palette.primary
                : palette.textSecondary,
            fontSize: AppText.caption,
            fontWeight: FontWeight.w600,
          ),
        ),
        prefixIconColor: palette.textSecondary,
        hintStyle: AppFonts.body(
          color: palette.textMuted,
          fontSize: AppText.caption,
        ),
        labelStyle: AppFonts.body(
          color: palette.textSecondary,
          fontSize: AppText.caption,
          fontWeight: FontWeight.w500,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: palette.primary,
          foregroundColor: palette.onPrimary,
          elevation: 0,
          minimumSize: const Size.fromHeight(AppDimens.buttonHeight),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppDimens.radiusButton),
          ),
          textStyle: AppFonts.body(
            fontSize: AppText.body,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.4,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: palette.primary,
          foregroundColor: palette.onPrimary,
          elevation: 0,
          minimumSize: const Size.fromHeight(AppDimens.buttonHeight),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppDimens.radiusButton),
          ),
          textStyle: AppFonts.body(
            fontSize: AppText.body,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.4,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: palette.primary,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          side: BorderSide(color: palette.primary, width: 1.4),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppDimens.radiusButton),
          ),
          textStyle: AppFonts.body(
            fontSize: AppText.body,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: palette.primary,
          textStyle: AppFonts.body(
            fontSize: AppText.body,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: palette.primary,
        foregroundColor: palette.onPrimary,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppDimens.radiusFAB),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: palette.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppDimens.radiusCard),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: palette.divider,
        thickness: 1,
        space: 1,
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: palette.textPrimary,
        unselectedLabelColor: palette.textMuted,
        dividerColor: palette.divider,
        indicatorColor: palette.primary,
        indicatorSize: TabBarIndicatorSize.label,
        indicator: UnderlineTabIndicator(
          borderSide: BorderSide(color: palette.primary, width: 3),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
        ),
        overlayColor: WidgetStateProperty.all(Colors.transparent),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: palette.card,
        selectedColor: palette.primary.withValues(alpha: 0.10),
        checkmarkColor: palette.primary,
        side: BorderSide(color: palette.border),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppDimens.radiusButton),
        ),
        labelStyle: AppFonts.body(
          fontSize: AppText.caption,
          fontWeight: FontWeight.w600,
          color: palette.textPrimary,
        ),
        secondaryLabelStyle: AppFonts.body(
          fontSize: AppText.caption,
          fontWeight: FontWeight.w700,
          color: palette.primary,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        showCheckmark: true,
      ),
      listTileTheme: ListTileThemeData(
        iconColor: palette.textSecondary,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppDimens.radiusCard),
        ),
        titleTextStyle: AppFonts.body(
          fontSize: AppText.body,
          fontWeight: FontWeight.w600,
          color: palette.textPrimary,
        ),
        subtitleTextStyle: AppFonts.body(
          fontSize: AppText.caption,
          color: palette.textSecondary,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: palette.surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: palette.border,
        constraints: const BoxConstraints(maxWidth: 640),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        width: 560,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppDimens.radiusInput),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: palette.primary,
        linearTrackColor: palette.divider,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? palette.primary
              : palette.textMuted,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? palette.primaryLight
              : palette.border,
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? palette.primary
              : Colors.transparent,
        ),
        side: BorderSide(color: palette.textMuted, width: 1.4),
      ),
    );
  }
}
