import 'package:flutter/material.dart';
import 'package:garage_manager/theme/app_fonts.dart';
import 'package:provider/provider.dart';

import '../../data/api/api_config.dart';
import '../../providers/auth_provider.dart';
import '../../providers/garage_provider.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_palette.dart';
import '../../theme/app_text.dart';
import '../../utils/permissions.dart';
import '../../widgets/permission_gate.dart';
import '../auth/accept_invite_screen.dart';
import '../auth/garage_switcher.dart';
import '../billing/billing_screen.dart';
import '../catalog/price_list_screen.dart';
import '../expenses/expenses_list_screen.dart';
import '../quotations/quotations_list_screen.dart';
import '../settings/garage_settings_screen.dart';
import '../settings/delete_account_dialog.dart';
import '../settings/profile_screen.dart';
import '../staff/staff_list_screen.dart';
import '../team/members_screen.dart';

/// Bottom-tab Profile / Account screen (GARAGI-style header + soft tool grid).
class MoreMenuScreen extends StatelessWidget {
  const MoreMenuScreen({super.key});

  void _push(BuildContext context, Widget screen) => Navigator.of(
    context,
    rootNavigator: true,
  ).push(MaterialPageRoute(builder: (_) => screen));

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<GarageProvider>();
    final auth = context.watch<AuthProvider>();
    final palette = context.palette;
    final garage = provider.profile;
    final user = auth.user;
    final membership = auth.currentMembership;

    final userName = user?.name.trim() ?? '';
    final displayName = userName.isNotEmpty ? userName : garage.name;
    // The banner is the garage's, so its tile shows the garage initial.
    final initial = garage.name.trim().isEmpty
        ? '?'
        : String.fromCharCode(garage.name.trim().runes.first).toUpperCase();
    final subtitle = [
      if (user?.email != null && user!.email.isNotEmpty) user.email,
      if (membership != null)
        '${membership.role[0].toUpperCase()}${membership.role.substring(1)}',
      if (garage.city.isNotEmpty) garage.city,
    ].join(' · ');

    return Scaffold(
      backgroundColor: palette.background,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            Row(
              children: [
                // Back when opened from Home's avatar (pushed, not a tab).
                if (ModalRoute.of(context)?.canPop ?? false) ...[
                  const BackButton(),
                  const SizedBox(width: 4),
                ],
                Text(
                  'More',
                  style: AppFonts.display(
                    fontSize: AppText.display,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            // Compact profile card: garage initial, garage + person, and a
            // shortcut to edit the profile (was a 132pt gradient banner).
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [palette.primary, palette.primaryDark],
                ),
                borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                boxShadow: AppDimens.accentGlow(palette.primary),
              ),
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => _push(context, const ProfileScreen()),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                    child: Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            initial,
                            style: AppFonts.display(
                              fontSize: AppText.headline,
                              fontWeight: FontWeight.w800,
                              color: palette.primary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                garage.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppFonts.display(
                                  fontSize: AppText.title,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                [
                                  if (userName.isNotEmpty) displayName,
                                  if (subtitle.isNotEmpty) subtitle,
                                ].join(' · '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppFonts.body(
                                  fontSize: AppText.label,
                                  fontWeight: FontWeight.w500,
                                  color: Colors.white.withValues(alpha: 0.88),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          color: Colors.white.withValues(alpha: 0.9),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            if (garage.gstin.isEmpty) ...[
              const SizedBox(height: 12),
              Material(
                color: palette.primaryLight,
                borderRadius: BorderRadius.circular(AppDimens.radiusInput),
                child: InkWell(
                  borderRadius: BorderRadius.circular(AppDimens.radiusInput),
                  onTap: () => _push(context, const GarageSettingsScreen()),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.info_outline_rounded,
                          size: 18,
                          color: palette.primary,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Add GSTIN so bills print as tax invoices',
                            style: AppFonts.body(
                              fontSize: AppText.caption,
                              fontWeight: FontWeight.w600,
                              color: palette.primary,
                            ),
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          color: palette.primary,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],

            const SizedBox(height: 28),
            Text(
              'Workshop tools',
              style: AppFonts.body(
                fontSize: AppText.title,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Everything that keeps the floor moving',
              style: AppFonts.body(
                fontSize: AppText.caption,
                color: palette.textSecondary,
              ),
            ),
            const SizedBox(height: 14),

            // —— GARAGI soft icon grid ——
            _ToolGrid(
              tiles: [
                _ToolTile(
                  icon: Icons.description_outlined,
                  label: 'Estimates',
                  permission: Permissions.quotationsManage,
                  onTap: () => _push(context, const QuotationsListScreen()),
                ),
                _ToolTile(
                  icon: Icons.inventory_2_outlined,
                  label: 'Price list',
                  permission: Permissions.jobcardsManage,
                  onTap: () => _push(context, const PriceListScreen()),
                ),
                _ToolTile(
                  icon: Icons.account_balance_wallet_outlined,
                  label: 'Expenses',
                  permission: Permissions.expensesManage,
                  onTap: () => _push(context, const ExpensesListScreen()),
                ),
                _ToolTile(
                  icon: Icons.people_outline_rounded,
                  label: 'Staff',
                  permission: Permissions.staffManage,
                  onTap: () => _push(context, const StaffListScreen()),
                ),
                _ToolTile(
                  icon: Icons.calendar_month_outlined,
                  label: 'Attendance & payroll',
                  permission: Permissions.attendanceManage,
                  onTap: () => _push(context, const StaffListScreen()),
                ),
                _ToolTile(
                  icon: Icons.storefront_outlined,
                  label: 'Garage settings',
                  permission: Permissions.settingsManage,
                  onTap: () => _push(context, const GarageSettingsScreen()),
                ),
              ],
            ),

            const SizedBox(height: 28),
            Text(
              'Account',
              style: AppFonts.body(
                fontSize: AppText.title,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            _AccountCard(
              children: [
                if (!ApiConfig.useMock) ...[
                  _Row(
                    icon: Icons.person_outline_rounded,
                    title: 'Edit profile',
                    subtitle: auth.isEmailVerified
                        ? 'Name and password'
                        : 'Name, password · email not verified',
                    onTap: () => _push(context, const ProfileScreen()),
                  ),
                  _Row(
                    icon: Icons.credit_card_outlined,
                    title: 'Subscription',
                    subtitle: 'Plan and billing',
                    onTap: () => _push(context, const BillingScreen()),
                  ),
                  _Row(
                    icon: Icons.group_outlined,
                    title: 'Team logins',
                    subtitle: 'Invite staff to the app',
                    onTap: () => _push(context, const MembersScreen()),
                  ),
                  _Row(
                    icon: Icons.swap_horiz_rounded,
                    title: 'Switch garage',
                    onTap: () => GarageSwitcherSheet.show(context),
                  ),
                  _Row(
                    icon: Icons.mail_outline_rounded,
                    title: 'Accept invite',
                    subtitle: 'Join another workshop',
                    onTap: () => _push(context, const AcceptInviteScreen()),
                  ),
                  _Row(
                    icon: Icons.logout_rounded,
                    title: 'Sign out',
                    showChevron: false,
                    onTap: () => _confirmSignOut(context, auth),
                  ),
                  _Row(
                    icon: Icons.delete_outline_rounded,
                    title: 'Delete account',
                    destructive: true,
                    showChevron: false,
                    onTap: () => showDeleteAccountDialog(context),
                  ),
                ] else
                  _Row(
                    icon: Icons.science_outlined,
                    title: 'Demo mode',
                    subtitle: 'Signed in with mock data',
                    showChevron: false,
                    onTap: () {},
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmSignOut(BuildContext context, AuthProvider auth) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text(
          'You can sign back in with your email and password.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (ok == true) await auth.logout();
  }
}

class _ToolTile {
  const _ToolTile({
    required this.icon,
    required this.label,
    required this.permission,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final String permission;
  final VoidCallback onTap;
}

class _ToolGrid extends StatelessWidget {
  const _ToolGrid({required this.tiles});
  final List<_ToolTile> tiles;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 12.0;
        final width = (constraints.maxWidth - gap * 2) / 3;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final tile in tiles)
              // Fixed height so a two-line label ("Attendance & payroll")
              // doesn't make one tile taller than its row.
              SizedBox(
                width: width,
                height: 104,
                child: _GatedTool(tile: tile),
              ),
          ],
        );
      },
    );
  }
}

class _GatedTool extends StatelessWidget {
  const _GatedTool({required this.tile});
  final _ToolTile tile;

  @override
  Widget build(BuildContext context) {
    return PermissionGate(
      permission: tile.permission,
      fallback: _ToolButton(
        icon: tile.icon,
        label: tile.label,
        locked: true,
        onTap: () => showPermissionDeniedSnackBar(context),
      ),
      child: _ToolButton(icon: tile.icon, label: tile.label, onTap: tile.onTap),
    );
  }
}

class _ToolButton extends StatelessWidget {
  const _ToolButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.locked = false,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool locked;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final iconColor = locked ? palette.textMuted : palette.primary;
    final textColor = locked ? palette.textMuted : palette.textPrimary;
    // White tile with a hairline border, like every other card (grey on the
    // grey page background read as disabled).
    return Material(
      color: palette.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppDimens.radiusTile),
        side: BorderSide(color: palette.border),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppDimens.radiusTile),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 12, 8, 10),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(icon, size: 28, color: iconColor),
                  if (locked)
                    Positioned(
                      right: -10,
                      top: -6,
                      child: Icon(
                        Icons.lock_outline_rounded,
                        size: 14,
                        color: palette.textMuted,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppFonts.body(
                  fontSize: AppText.label,
                  fontWeight: FontWeight.w600,
                  height: 1.2,
                  color: textColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(AppDimens.radiusCard),
        border: Border.all(color: palette.border),
        boxShadow: AppDimens.cardShadow(palette.textPrimary),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) Divider(height: 1, color: palette.divider),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.showChevron = true,
    this.destructive = false,
  });
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;
  final bool showChevron;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final color = destructive ? palette.absent : palette.textPrimary;
    final iconColor = destructive ? palette.absent : palette.primary;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: destructive
                    ? palette.absent.withValues(alpha: 0.08)
                    : palette.cardAlt,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, size: 20, color: iconColor),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppFonts.body(
                      fontSize: AppText.body,
                      fontWeight: FontWeight.w600,
                      color: color,
                    ),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      style: AppFonts.body(
                        fontSize: AppText.label,
                        color: palette.textSecondary,
                      ),
                    ),
                ],
              ),
            ),
            if (showChevron)
              Icon(Icons.chevron_right_rounded, color: palette.textMuted),
          ],
        ),
      ),
    );
  }
}
