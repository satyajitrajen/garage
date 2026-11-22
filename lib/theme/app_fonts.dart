import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// App typeface: Manrope for UI and display/headlines.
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
  }) => GoogleFonts.manrope(
    fontSize: fontSize,
    fontWeight: fontWeight,
    fontStyle: fontStyle,
    color: color,
    height: height,
    letterSpacing: letterSpacing,
    decoration: decoration,
  );

  static String? get bodyFamily => GoogleFonts.manrope().fontFamily;
  static String? get displayFamily => GoogleFonts.manrope().fontFamily;
}
