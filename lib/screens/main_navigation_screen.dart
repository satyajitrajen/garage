import 'dart:ui';
import '../widgets/nav_bar_inset.dart';

import 'package:flutter/material.dart';
import 'package:garage_manager/theme/app_fonts.dart';
import 'package:provider/provider.dart';

import '../providers/garage_provider.dart';
import '../theme/app_palette.dart';
import '../theme/app_text.dart';
import 'customers/customers_list_screen.dart';
import 'dashboard/dashboard_screen.dart';
import 'invoices/invoices_list_screen.dart';
import 'job_cards/job_cards_list_screen.dart';
import 'more/more_menu_screen.dart';

class MainNavigationScreen extends StatefulWidget {
  final int initialIndex;

  const MainNavigationScreen({super.key, this.initialIndex = 0});

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen>
    with WidgetsBindingObserver {
  late int _currentIndex;
  DateTime _lastRefresh = DateTime.now();

  /// Re-fetch when the app comes back to the foreground or the user switches
  /// tabs, so changes made on another device show up without a restart.
  /// Throttled: switching tabs quickly must not hammer the API.
  void _refreshIfStale() {
    final now = DateTime.now();
    if (now.difference(_lastRefresh) < const Duration(seconds: 30)) return;
    _lastRefresh = now;
    final provider = context.read<GarageProvider>();
    if (!provider.isLoading) provider.refresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshIfStale();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  final List<Widget> _screens = const [
    DashboardScreen(),
    JobCardsListScreen(),
    CustomersListScreen(),
    InvoicesListScreen(),
    MoreMenuScreen(),
  ];

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<GarageProvider>(context);
    final palette = context.palette;

    final activeVehiclesCount = provider.activeVehiclesUnderMaintenanceCount;
    final pendingInvoicesCount = provider.invoices
        .where((i) => i.balanceDue > 0)
        .length;

    if (provider.isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (provider.loadError != null) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 40),
              const SizedBox(height: 12),
              const Text('Failed to load garage data'),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: provider.load,
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    // Keep the existing floating glass pill nav (not the white mock bar).
    return Scaffold(
      backgroundColor: palette.background,
      extendBody: true,
      // Pill (52) + its bottom margin (10); the Scaffold already adds the
      // device safe-area inset for the FAB.
      body: NavBarInset(
        height: 62,
        child: IndexedStack(index: _currentIndex, children: _screens),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(14, 0, 14, 10),
        child: _GlassPillNav(
          currentIndex: _currentIndex,
          onTap: (i) {
            setState(() => _currentIndex = i);
            _refreshIfStale();
          },
          items: [
            const _PillNavItem(
              icon: Icons.home_outlined,
              selectedIcon: Icons.home_rounded,
              label: 'Home',
            ),
            _PillNavItem(
              icon: Icons.car_repair_outlined,
              selectedIcon: Icons.car_repair_rounded,
              label: 'Jobs',
              badgeCount: activeVehiclesCount,
            ),
            const _PillNavItem(
              icon: Icons.people_alt_outlined,
              selectedIcon: Icons.people_alt_rounded,
              label: 'Customers',
            ),
            _PillNavItem(
              icon: Icons.receipt_long_outlined,
              selectedIcon: Icons.receipt_long_rounded,
              label: 'Bills',
              badgeCount: pendingInvoicesCount,
            ),
            const _PillNavItem(
              icon: Icons.person_outline_rounded,
              selectedIcon: Icons.person_rounded,
              label: 'Profile',
            ),
          ],
        ),
      ),
    );
  }
}

class _PillNavItem {
  const _PillNavItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    this.badgeCount = 0,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final int badgeCount;
}

class _GlassPillNav extends StatelessWidget {
  const _GlassPillNav({
    required this.currentIndex,
    required this.onTap,
    required this.items,
  });

  final int currentIndex;
  final ValueChanged<int> onTap;
  final List<_PillNavItem> items;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return ClipRRect(
      borderRadius: BorderRadius.circular(32),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          height: 52,
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(32),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.28),
              width: 1,
            ),
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [
                const Color(0xFF3A2A2C).withValues(alpha: 0.88),
                const Color(0xFF5A5456).withValues(alpha: 0.82),
                const Color(0xFF8A8688).withValues(alpha: 0.78),
              ],
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.18),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            children: [
              for (var i = 0; i < items.length; i++)
                Expanded(
                  flex: currentIndex == i ? 4 : 2,
                  child: _PillNavButton(
                    item: items[i],
                    selected: currentIndex == i,
                    accent: palette.primary,
                    onTap: () => onTap(i),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PillNavButton extends StatelessWidget {
  const _PillNavButton({
    required this.item,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  final _PillNavItem item;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final iconColor = selected
        ? Colors.white
        : Colors.white.withValues(alpha: 0.78);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          height: 44,
          padding: EdgeInsets.symmetric(horizontal: selected ? 8 : 0),
          decoration: BoxDecoration(
            color: selected ? accent : Colors.transparent,
            borderRadius: BorderRadius.circular(24),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: accent.withValues(alpha: 0.35),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(
                    selected ? item.selectedIcon : item.icon,
                    size: 20,
                    color: iconColor,
                  ),
                  if (!selected && item.badgeCount > 0)
                    Positioned(
                      top: -4,
                      right: -8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        constraints: const BoxConstraints(
                          minWidth: 14,
                          minHeight: 14,
                        ),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: accent,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.35),
                            width: 1,
                          ),
                        ),
                        child: Text(
                          '${item.badgeCount > 9 ? '9+' : item.badgeCount}',
                          style: AppFonts.body(
                            fontSize: 9,
                            height: 1,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              if (selected) ...[
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    item.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppFonts.body(
                      fontSize: AppText.label,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
