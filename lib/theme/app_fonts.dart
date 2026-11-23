import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// App typefaces: Manrope for UI/body text, Poppins for display — screen
/// titles, headlines, hero lines and big figures.
class AppFonts {
  AppFonts._();

  /// Primary UI face — buttons, lists, forms, captions.
  static TextStyle body({
    double? fontSize,
    FontWeight? fontWeight,
    FontStyle? fontStyle,
    Color? color,
    double? height,
    double? letterSpacing,
    TextDecoration? decoration,
  }) => GoogleFonts.manrope(
    fontSize: fontSize,
    fontWeight: fontWeight,
    fontStyle: fontStyle,
    color: color,
    height: height,
    letterSpacing: letterSpacing,
    decoration: decoration,
  );

  /// Display / brand face — screen titles, hero lines, big figures.
  static TextStyle display({
    double? fontSize,
    FontWeight? fontWeight,
    FontStyle? fontStyle,
    Color? color,
    double? height,
    double? letterSpacing,
    TextDecoration? decoration,
  }) => GoogleFonts.poppins(
    fontSize: fontSize,
    fontWeight: fontWeight,
    fontStyle: fontStyle,
    color: color,
    height: height,
    letterSpacing: letterSpacing,
    decoration: decoration,
  );

  /// Money and big numbers. Manrope, because Poppins draws ₹ with an odd
  /// strike that reads like "ƶ".
  static TextStyle figure({
    double? fontSize,
    FontWeight fontWeight = FontWeight.w800,
    Color? color,
    double? height,
  }) => GoogleFonts.manrope(
    fontSize: fontSize,
    fontWeight: fontWeight,
    color: color,
    height: height,
    fontFeatures: const [FontFeature.tabularFigures()],
  );

  static String? get bodyFamily => GoogleFonts.manrope().fontFamily;
  static String? get displayFamily => GoogleFonts.poppins().fontFamily;
}
