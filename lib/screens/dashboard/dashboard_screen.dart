import 'package:flutter/material.dart';
import 'package:garage_manager/theme/app_fonts.dart';
import 'package:provider/provider.dart';

import '../../models/customer.dart';
import '../../models/job_card.dart';
import '../../models/vehicle.dart';
import '../../providers/auth_provider.dart';
import '../../providers/garage_provider.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_palette.dart';
import '../../theme/app_text.dart';
import '../../utils/app_snack_bar.dart';
import '../../utils/currency_formatter.dart';
import '../../utils/date_formatter.dart';
import '../../utils/error_message.dart';
import '../../widgets/book_service_card.dart';
import '../../widgets/premium_widgets.dart';
import '../../widgets/status_badge.dart';
import '../../widgets/subscription_banner.dart';
import '../customers/customer_detail_screen.dart';
import '../customers/customers_list_screen.dart';
import '../invoices/invoices_list_screen.dart';
import '../job_cards/job_card_detail_screen.dart';
import '../job_cards/job_cards_list_screen.dart';
import '../more/more_menu_screen.dart';

/// Home: match the premium mock — welcome + SUV, start work, money, workshop.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _push(Widget screen) => Navigator.of(
    context,
    rootNavigator: true,
  ).push(MaterialPageRoute(builder: (_) => screen));

  Future<void> _refresh() async {
    try {
      await context.read<GarageProvider>().refresh();
    } catch (e) {
      if (!mounted) return;
      showAppSnackBar(context, errorMessage(e), type: SnackBarType.error);
    }
  }

  String _initials(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'N';
    if (parts.length == 1) {
      return String.fromCharCode(parts.first.runes.first).toUpperCase();
    }
    return (String.fromCharCode(parts.first.runes.first) +
            String.fromCharCode(parts.last.runes.first))
        .toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<GarageProvider>();
    final auth = context.watch<AuthProvider>();
    final palette = context.palette;
    final shop = provider.profile.name;
    final userName = (auth.user?.name.trim().isNotEmpty ?? false)
        ? auth.user!.name.trim()
        : 'there';
    final avatarInitial = _initials(userName);

    return Scaffold(
      backgroundColor: palette.background,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            // Extra bottom inset so content clears the floating glass pill.
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
            children: [
              PremiumHomeHeader(
                shopName: shop.isEmpty ? 'NT Garage & Body Shop' : shop,
                initial: avatarInitial,
                notificationCount: provider.activeJobCards.length.clamp(0, 9),
                onAvatar: () => _push(const MoreMenuScreen()),
              ),
              const SizedBox(height: 2),
              PremiumWelcomeHero(userName: userName),
              const SizedBox(height: 2),
              const SubscriptionBanner(),
              TextField(
                controller: _search,
                onChanged: (v) => setState(() => _query = v.trim()),
                textInputAction: TextInputAction.search,
                style: AppFonts.body(fontSize: AppText.body),
                decoration: InputDecoration(
                  hintText: 'Search plate, phone or customer name',
                  hintStyle: AppFonts.body(
                    fontSize: AppText.body,
                    color: palette.textMuted,
                  ),
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    color: palette.textMuted,
                  ),
                  filled: true,
                  fillColor: palette.surface,
                  contentPadding: const EdgeInsets.symmetric(vertical: 14),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(color: palette.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(color: palette.border),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(color: palette.primary, width: 1.4),
                  ),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear',
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => setState(() {
                            _search.clear();
                            _query = '';
                          }),
                        ),
                ),
              ),
              const SizedBox(height: 14),
              if (_query.isNotEmpty)
                ..._searchResults(provider, palette)
              else ...[
                const BookServiceCard(),
                const SizedBox(height: 14),
                _MoneyToday(provider: provider),
                const SizedBox(height: 22),
                _SectionTitle(
                  'In the workshop',
                  count: provider.activeJobCards.length,
                  action: 'All jobs',
                  onAction: () => _push(const JobCardsListScreen()),
                ),
                _workshopList(provider, palette),
              ],
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _searchResults(GarageProvider provider, AppPalette palette) {
    final q = _query.toLowerCase();
    final plateQ = q.replaceAll(' ', '');
    final vehicles = provider.vehicles
        .where(
          (v) => v.registrationNumber
              .toLowerCase()
              .replaceAll(' ', '')
              .contains(plateQ),
        )
        .take(8)
        .toList();
    final customers = provider.customers
        .where(
          (c) =>
              c.name.toLowerCase().contains(q) ||
              c.phone.replaceAll(' ', '').contains(plateQ),
        )
        .take(8)
        .toList();
    if (vehicles.isEmpty && customers.isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 32),
          child: Column(
            children: [
              Text(
                'No match for "$_query"',
                style: AppFonts.body(color: palette.textSecondary),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () => _push(const CustomersListScreen()),
                child: const Text('Add a customer'),
              ),
            ],
          ),
        ),
      ];
    }
    return [
      for (final v in vehicles) ...[
        _SearchCard(
          title: v.registrationNumber,
          subtitle: [
            v.displayName,
            if (provider.getCustomerById(v.customerId) != null)
              provider.getCustomerById(v.customerId)!.name,
          ].join(' · '),
          onTap: () {
            final owner = provider.getCustomerById(v.customerId);
            if (owner != null) {
              _push(CustomerDetailScreen(customer: owner));
            }
          },
        ),
        const SizedBox(height: 8),
      ],
      for (final c in customers) ...[
        _SearchCard(
          title: c.name,
          subtitle: c.phone,
          onTap: () => _push(CustomerDetailScreen(customer: c)),
        ),
        const SizedBox(height: 8),
      ],
    ];
  }

  Widget _workshopList(GarageProvider provider, AppPalette palette) {
    final jobs = provider.activeJobCards
      ..sort(
        (a, b) => a.promisedDeliveryDate.compareTo(b.promisedDeliveryDate),
      );
    if (jobs.isEmpty) {
      return const _Empty('No vehicles in the workshop.');
    }
    return Column(
      children: [
        for (final jc in jobs.take(5)) ...[
          _WorkshopJobCard(
            job: jc,
            vehicle: provider.getVehicleById(jc.vehicleId),
            customer: provider.getCustomerById(jc.customerId),
            onTap: () => _push(JobCardDetailScreen(jobCardId: jc.id)),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _MoneyToday extends StatelessWidget {
  const _MoneyToday({required this.provider});
  final GarageProvider provider;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final due = provider.totalPendingPayments;
    return Row(
      children: [
        PremiumStatTile(
          label: 'Collected today',
          value: CurrencyFormatter.format(provider.todayCollection),
          icon: Icons.payments_outlined,
          iconColor: palette.paid,
          iconBg: palette.paid.withValues(alpha: 0.12),
        ),
        const SizedBox(width: 8),
        PremiumStatTile(
          label: 'Spent today',
          value: CurrencyFormatter.format(provider.todayExpenses),
          icon: Icons.shopping_cart_outlined,
          iconColor: palette.primary,
          iconBg: palette.primary.withValues(alpha: 0.10),
        ),
        const SizedBox(width: 8),
        PremiumStatTile(
          label: 'Due from customers',
          value: CurrencyFormatter.format(due),
          icon: Icons.groups_outlined,
          iconColor: palette.pending,
          iconBg: palette.pending.withValues(alpha: 0.12),
          valueColor: due > 0 ? palette.pending : palette.textPrimary,
          onTap: () => Navigator.of(
            context,
            rootNavigator: true,
          ).push(MaterialPageRoute(builder: (_) => const InvoicesListScreen())),
        ),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title, {this.count, this.action, this.onAction});
  final String title;
  final int? count;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              count == null ? title : '$title ($count)',
              style: AppFonts.body(
                fontSize: AppText.body,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          if (action != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                foregroundColor: palette.primary,
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    action!,
                    style: AppFonts.body(
                      fontSize: AppText.label,
                      fontWeight: FontWeight.w700,
                      color: palette.primary,
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: palette.primary,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _WorkshopJobCard extends StatelessWidget {
  const _WorkshopJobCard({
    required this.job,
    required this.vehicle,
    required this.customer,
    required this.onTap,
  });

  final JobCard job;
  final Vehicle? vehicle;
  final Customer? customer;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final late = job.promisedDeliveryDate.isBefore(DateTime.now());
    final dueLabel = late
        ? 'Late · ${AppDateFormatter.formatTime(job.promisedDeliveryDate)}'
        : 'Due ${AppDateFormatter.formatRelative(job.promisedDeliveryDate)}';

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Ink(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
          decoration: BoxDecoration(
            color: palette.card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: palette.border),
            boxShadow: AppDimens.cardShadow(palette.textPrimary),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: palette.primary.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: Icon(
                  Icons.directions_car_filled_rounded,
                  color: palette.primary,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      vehicle?.registrationNumber ?? job.jobCardNumber,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppFonts.body(
                        fontSize: AppText.body,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        vehicle?.displayName,
                        customer?.name,
                      ].whereType<String>().join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppFonts.body(
                        fontSize: AppText.label,
                        color: palette.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(
                          Icons.schedule_rounded,
                          size: 14,
                          color: late ? palette.absent : palette.textMuted,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            dueLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppFonts.body(
                              fontSize: AppText.label,
                              color: late ? palette.absent : palette.textMuted,
                              fontWeight: late
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              StatusBadge.fromJobStatus(job.status),
            ],
          ),
        ),
      ),
    );
  }
}

class _SearchCard extends StatelessWidget {
  const _SearchCard({
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return PremiumCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: AppFonts.body(
              fontSize: AppText.body,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: AppFonts.body(
              fontSize: AppText.label,
              color: palette.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 16),
    child: Text(text, style: AppFonts.body(color: context.palette.textMuted)),
  );
}
