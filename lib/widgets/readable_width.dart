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
