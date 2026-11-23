import 'package:flutter/material.dart';
import 'package:garage_manager/theme/app_fonts.dart';
import '../theme/app_dimens.dart';
import '../theme/app_palette.dart';
import '../theme/app_text.dart';

class EmptyStateWidget extends StatelessWidget {
  final IconData icon;
  final String title;
  final String description;
  final String? buttonText;
  final VoidCallback? onButtonPressed;

  const EmptyStateWidget({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    this.buttonText,
    this.onButtonPressed,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        // Always scrollable so a parent RefreshIndicator works on empty lists.
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 48),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: constraints.hasBoundedHeight
                ? (constraints.maxHeight - 96).clamp(0, double.infinity)
                : 0,
          ),
          child: Center(
            child: ConstrainedBox(
              // Keep the empty state readable on tablets.
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // Soft grey tile + red icon (GARAGI service-tile language).
                  Container(
                    width: 88,
                    height: 88,
                    decoration: BoxDecoration(
                      color: palette.cardAlt,
                      borderRadius: BorderRadius.circular(AppDimens.radiusTile),
                    ),
                    child: Icon(icon, size: 40, color: palette.primary),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: AppFonts.body(
                      fontSize: AppText.title,
                      fontWeight: FontWeight.w700,
                      color: palette.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    description,
                    textAlign: TextAlign.center,
                    style: AppFonts.body(
                      fontSize: AppText.body,
                      color: palette.textSecondary,
                      height: 1.4,
                    ),
                  ),
                  if (buttonText != null && onButtonPressed != null) ...[
                    const SizedBox(height: 24),
                    // Sentence case with a + icon, like every other button
                    // (all-caps read as shouting).
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: onButtonPressed,
                        icon: const Icon(Icons.add_rounded),
                        label: Text(buttonText!),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
