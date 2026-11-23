import 'package:flutter/material.dart';

import '../theme/app_palette.dart';
import '../theme/app_text.dart';

/// Severity of an app-wide snack bar, mapped onto the status colors the
/// screens already use for this kind of feedback.
enum SnackBarType { success, error, info }

/// Shows a themed snack bar, hiding any currently visible one first so
/// rapid successive messages replace each other instead of queueing up.
void showAppSnackBar(
  BuildContext context,
  String message, {
  SnackBarType type = SnackBarType.info,
  String? actionLabel,
  VoidCallback? onAction,
}) {
  final hasAction = actionLabel != null && onAction != null;
  final Color background = switch (type) {
    // Status colors from the palette; info is near-black — brand red is
    // reserved for actions (spec color-usage ratio).
    SnackBarType.success => AppPalette.light.paid,
    SnackBarType.error => AppPalette.light.absent,
    SnackBarType.info => AppPalette.light.textPrimary,
  };

  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              switch (type) {
                SnackBarType.success => Icons.check_circle_rounded,
                SnackBarType.error => Icons.error_rounded,
                SnackBarType.info => Icons.info_rounded,
              },
              color: Colors.white,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: AppText.body,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
        backgroundColor: background,
        behavior: SnackBarBehavior.floating,
        // Short-lived so it doesn't sit over a screen's bottom action button
        // (e.g. "Create Bill"); errors stay longer with a close button.
        duration: type == SnackBarType.error || hasAction
            ? const Duration(seconds: 4)
            : const Duration(seconds: 2),
        action: hasAction
            ? SnackBarAction(
                label: actionLabel,
                textColor: Colors.white,
                onPressed: onAction,
              )
            : null,
        showCloseIcon: type == SnackBarType.error,
        closeIconColor: Colors.white,
        dismissDirection: DismissDirection.horizontal,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
}
