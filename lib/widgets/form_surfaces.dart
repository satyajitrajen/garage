import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../theme/app_fonts.dart';
import '../theme/app_palette.dart';
import '../theme/app_text.dart';

/// How the app presents forms (instead of centred popups, which got cramped
/// and scrolled inside a small box):
/// - [FormPage]: a full screen for real forms (several fields, choices or
///   checklists), opened with [pushFormPage]. The main action is pinned at
///   the bottom so it's always reachable above the keyboard.
/// - [showFormSheet]: a bottom sheet for short forms (one to three fields).
/// - Centred `AlertDialog`s stay only for yes/no confirmations.

/// Opens [page] as a full-screen form that slides up and returns its result
/// (the page pops with `Navigator.pop(context, value)`).
Future<T?> pushFormPage<T>(BuildContext context, Widget page) {
  return Navigator.of(
    context,
    rootNavigator: true,
  ).push<T>(MaterialPageRoute<T>(fullscreenDialog: true, builder: (_) => page));
}

/// Full-screen form scaffold: close (×) in the app bar, scrolling content,
/// and the primary action pinned at the bottom.
class FormPage extends StatelessWidget {
  const FormPage({
    super.key,
    required this.title,
    required this.children,
    required this.actionLabel,
    required this.onAction,
    this.subtitle,
    this.busy = false,
    this.actionIcon,
  });

  final String title;
  final String? subtitle;
  final List<Widget> children;
  final String actionLabel;
  final IconData? actionIcon;

  /// Null disables the button.
  final VoidCallback? onAction;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        centerTitle: false,
        titleSpacing: 0,
        leading: IconButton(
          tooltip: 'Close',
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(
          title,
          style: AppFonts.display(
            fontSize: AppText.headline,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: [
            if (subtitle != null) ...[
              Text(
                subtitle!,
                style: AppFonts.body(
                  fontSize: AppText.caption,
                  color: palette.textSecondary,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 16),
            ],
            ...children,
          ],
        ),
      ),
      bottomNavigationBar: _ActionBar(
        label: actionLabel,
        icon: actionIcon,
        busy: busy,
        onPressed: onAction,
      ),
    );
  }
}

/// White section card used inside a [FormPage] to group related fields.
class FormSection extends StatelessWidget {
  const FormSection({super.key, this.title, required this.children});

  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null)
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 8),
              child: Text(
                title!,
                style: AppFonts.body(
                  fontSize: AppText.caption,
                  fontWeight: FontWeight.w700,
                  color: palette.textSecondary,
                ),
              ),
            ),
          // Material (not a coloured Container) so list tiles and switches
          // inside keep their ink ripple.
          Material(
            color: palette.card,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: palette.border),
            ),
            clipBehavior: Clip.antiAlias,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Shows a short form as a bottom sheet: drag handle, title, optional
/// subtitle, the fields from [builder], and a full-width primary action.
/// The sheet lifts above the keyboard. [builder] gets the sheet's context
/// (pop it with a value to return a result) and a `setState` for the sheet.
Future<T?> showFormSheet<T>(
  BuildContext context, {
  required String title,
  String? subtitle,
  required Widget Function(BuildContext context, StateSetter setState) builder,
}) {
  return showModalBottomSheet<T>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: StatefulBuilder(
            builder: (sheetCtx, setState) {
              final palette = sheetCtx.palette;
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    title,
                    style: AppFonts.display(
                      fontSize: AppText.headline,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: AppFonts.body(
                        fontSize: AppText.caption,
                        color: palette.textSecondary,
                        height: 1.4,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  builder(sheetCtx, setState),
                ],
              );
            },
          ),
        ),
      ),
    ),
  );
}

/// Full-width primary button for the bottom of a form sheet or page.
class FormPrimaryButton extends StatelessWidget {
  const FormPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.busy = false,
    this.icon,
    this.destructive = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool busy;
  final IconData? icon;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final bg = destructive ? palette.absent : palette.primary;
    final child = busy
        ? const SizedBox(
            height: 20,
            width: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: Colors.white,
            ),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 18),
                const SizedBox(width: 8),
              ],
              Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
            ],
          );
    return FilledButton(
      onPressed: busy ? null : onPressed,
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 50),
        backgroundColor: bg,
        foregroundColor: palette.onPrimary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: AppFonts.body(
          fontSize: AppText.body,
          fontWeight: FontWeight.w700,
        ),
      ),
      child: child,
    );
  }
}

class _ActionBar extends StatelessWidget {
  const _ActionBar({
    required this.label,
    required this.onPressed,
    required this.busy,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool busy;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      decoration: BoxDecoration(
        color: palette.card,
        border: Border(top: BorderSide(color: palette.border)),
      ),
      // Rides above the keyboard so the action is always reachable.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: 8),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
          child: FormPrimaryButton(
            label: label,
            icon: icon,
            busy: busy,
            onPressed: onPressed,
          ),
        ),
      ),
    );
  }
}

/// iOS-style wheel date (and optionally time) picker in a bottom sheet,
/// replacing the centred calendar + clock popups. Returns the picked value,
/// or null when dismissed.
Future<DateTime?> showDateTimeSheet(
  BuildContext context, {
  required String title,
  required DateTime initial,
  required DateTime minimum,
  required DateTime maximum,
  bool withTime = true,
}) {
  var value = initial.isBefore(minimum)
      ? minimum
      : initial.isAfter(maximum)
      ? maximum
      : initial;
  return showFormSheet<DateTime>(
    context,
    title: title,
    builder: (ctx, _) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 200,
          child: CupertinoTheme(
            data: CupertinoThemeData(
              brightness: Theme.of(ctx).brightness,
              textTheme: CupertinoTextThemeData(
                dateTimePickerTextStyle: AppFonts.body(
                  fontSize: 17,
                  color: ctx.palette.textPrimary,
                ),
              ),
            ),
            child: CupertinoDatePicker(
              mode: withTime
                  ? CupertinoDatePickerMode.dateAndTime
                  : CupertinoDatePickerMode.date,
              initialDateTime: value,
              minimumDate: minimum,
              maximumDate: maximum,
              minuteInterval: 1,
              use24hFormat: false,
              onDateTimeChanged: (v) => value = v,
            ),
          ),
        ),
        const SizedBox(height: 12),
        FormPrimaryButton(
          label: 'Done',
          onPressed: () => Navigator.pop(ctx, value),
        ),
      ],
    ),
  );
}
