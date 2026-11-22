import 'package:flutter/widgets.dart';

/// Tells screens hosted inside the main tab shell how much of the bottom edge
/// the floating pill nav covers (the shell uses `extendBody: true`, so tab
/// content and FABs otherwise render underneath it).
class NavBarInset extends InheritedWidget {
  const NavBarInset({super.key, required this.height, required super.child});

  final double height;

  /// 0 when the screen is not inside the tab shell (e.g. pushed on its own).
  static double of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<NavBarInset>()?.height ?? 0;

  @override
  bool updateShouldNotify(NavBarInset oldWidget) => oldWidget.height != height;
}

/// Wraps a floating action button so it sits above the floating nav bar.
class AboveNavBar extends StatelessWidget {
  const AboveNavBar({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final inset = NavBarInset.of(context);
    if (inset == 0) return child;
    return Padding(
      padding: EdgeInsets.only(bottom: inset),
      child: child,
    );
  }
}
