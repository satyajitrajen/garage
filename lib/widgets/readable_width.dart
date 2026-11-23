import 'package:flutter/material.dart';

import '../theme/app_palette.dart';

/// On tablets / wide windows, centres the whole app in a phone-to-small-tablet
/// width column instead of stretching forms, lists and full-width buttons
/// across ~1,400pt. Narrow screens are untouched.
///
/// Also narrows [MediaQueryData.size] so widgets that size themselves from
/// the screen width (hero images, grids) lay out for the column, not the
/// device.
class ReadableWidth extends StatelessWidget {
  const ReadableWidth({super.key, required this.child});

  static const double maxWidth = 760;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    // App-wide: tapping outside a text field closes the keyboard. iOS number
    // pads have no Done key, so without this the keyboard could not be
    // dismissed and covered the Save buttons. Taps on fields and buttons
    // still go to them (the deeper recognizer wins the gesture arena).
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
      child: _column(context),
    );
  }

  Widget _column(BuildContext context) {
    final mq = MediaQuery.of(context);
    if (mq.size.width <= maxWidth) return child;
    return ColoredBox(
      color: context.palette.background,
      child: Center(
        child: SizedBox(
          width: maxWidth,
          // Clip decorative art that is offset past the screen edge.
          child: ClipRect(
            child: MediaQuery(
              data: mq.copyWith(size: Size(maxWidth, mq.size.height)),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}
