import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/garage_provider.dart';

/// Pull-to-refresh that re-fetches garage data. The child must be scrollable
/// with always-scrollable physics (lists and [EmptyStateWidget] both are), so
/// the gesture also works on empty or short screens.
class GarageRefresh extends StatelessWidget {
  const GarageRefresh({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: () => context.read<GarageProvider>().refresh(),
      child: child,
    );
  }
}
