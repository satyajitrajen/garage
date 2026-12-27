import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garage_manager/theme/app_fonts.dart';
import 'package:google_fonts/google_fonts.dart';

/// Runs before every test file. Loads the bundled fonts first: a font that
/// arrives while a test runs asks for one more frame, which fails whichever
/// test happens to be ending ("An animation is still running").
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  // As in main.dart: only the fonts in assets/google_fonts.
  GoogleFonts.config.allowRuntimeFetching = false;
  for (final weight in const [
    FontWeight.w400,
    FontWeight.w500,
    FontWeight.w600,
    FontWeight.w700,
    FontWeight.w800,
  ]) {
    AppFonts.body(fontWeight: weight);
    AppFonts.display(fontWeight: weight);
  }
  await GoogleFonts.pendingFonts();
  await testMain();
}
