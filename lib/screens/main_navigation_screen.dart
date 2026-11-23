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

  /// Tab indexes, for [selectTab].
  static const int homeTab = 0, jobsTab = 1, customersTab = 2, billsTab = 3;
  static const int moreTab = 4;

  /// Switches the shell to [index] from a screen inside it (e.g. Home's
  /// avatar opens the More tab, keeping the nav bar). Returns false when
  /// [context] isn't under the shell.
  static bool selectTab(BuildContext context, int index) {
    final state = context.findAncestorStateOfType<_MainNavigationScreenState>();
    if (state == null) return false;
    state._select(index);
    return true;
  }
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

  void _select(int i) {
    setState(() => _currentIndex = i);
    _refreshIfStale();
  }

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
      // Padded, centred message with a normal-width button (the button used
      // to stretch edge to edge).
      return Scaffold(
        backgroundColor: palette.background,
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.cloud_off_rounded,
                    size: 44,
                    color: palette.textMuted,
                  ),
                  const SizedBox(height: 14),
                  Text(
                    "Couldn't load your garage",
                    textAlign: TextAlign.center,
                    style: AppFonts.display(
                      fontSize: AppText.headline,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Check your internet connection and try again.',
                    textAlign: TextAlign.center,
                    style: AppFonts.body(color: palette.textSecondary),
                  ),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: provider.load,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(160, 48),
                    ),
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Try again'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    // Keep the existing floating glass pill nav (not the white mock bar).
    return Scaffold(
      backgroundColor: palette.background,
      extendBody: true,
      // Pill (58) + its bottom margin (10); the Scaffold already adds the
      // device safe-area inset for the FAB.
      body: NavBarInset(
        height: 68,
        keyboardOpen: MediaQuery.viewInsetsOf(context).bottom > 0,
        child: IndexedStack(index: _currentIndex, children: _screens),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(14, 0, 14, 10),
        child: _GlassPillNav(
          currentIndex: _currentIndex,
          onTap: (i) {
            _select(i);
          },
          items: [
            const _PillNavItem(
              icon: Icons.space_dashboard_outlined,
              selectedIcon: Icons.space_dashboard_rounded,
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
            // Holds Estimates, Price list, Expenses, Staff and settings as
            // well as the account, so it's "More", not "Profile".
            const _PillNavItem(
              icon: Icons.grid_view_outlined,
              selectedIcon: Icons.grid_view_rounded,
              label: 'More',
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
      borderRadius: BorderRadius.circular(20),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          height: 58,
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          // Solid frosted charcoal (the old dark→light grey gradient looked
          // muddy over white cards).
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.10),
              width: 1,
            ),
            color: const Color(0xFF1C1718).withValues(alpha: 0.90),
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
        : Colors.white.withValues(alpha: 0.72);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            color: selected ? accent : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
          ),
          // Icon over a label on every tab, so staff can tell the tabs apart
          // without having to open each one.
          child: Column(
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
                      right: -9,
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
              const SizedBox(height: 2),
              Text(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.fade,
                softWrap: false,
                style: AppFonts.body(
                  fontSize: 10,
                  height: 1.2,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: iconColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
