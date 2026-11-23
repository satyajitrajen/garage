import 'package:flutter/widgets.dart';

/// Tells screens hosted inside the main tab shell how much of the bottom edge
/// the floating pill nav covers (the shell uses `extendBody: true`, so tab
/// content and FABs otherwise render underneath it).
class NavBarInset extends InheritedWidget {
  const NavBarInset({
    super.key,
    required this.height,
    this.keyboardOpen = false,
    required super.child,
  });

  final double height;

  /// Whether the on-screen keyboard is up. The shell reads it from its own
  /// MediaQuery: its Scaffold strips the keyboard inset from the tab screens.
  final bool keyboardOpen;

  /// 0 when the screen is not inside the tab shell (e.g. pushed on its own).
  static double of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<NavBarInset>()?.height ?? 0;

  @override
  bool updateShouldNotify(NavBarInset oldWidget) =>
      oldWidget.height != height || oldWidget.keyboardOpen != keyboardOpen;
}

/// Wraps a floating action button so it sits above the floating nav bar.
class AboveNavBar extends StatelessWidget {
  const AboveNavBar({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<NavBarInset>();
    // While typing (e.g. list search) the FAB would ride up over the rows.
    if (scope?.keyboardOpen ?? false) return const SizedBox.shrink();
    final inset = scope?.height ?? 0;
    if (inset == 0) return child;
    // The nav sits above the device's bottom safe area (home indicator), so
    // lift by that too, plus a small gap so the FAB doesn't touch the pill.
    final safeBottom = MediaQuery.viewPaddingOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: inset + safeBottom + 40),
      child: child,
    );
  }
}
