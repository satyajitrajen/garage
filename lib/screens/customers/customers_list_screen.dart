import 'package:flutter/material.dart';
import 'package:garage_manager/theme/app_fonts.dart';
import 'package:provider/provider.dart';
import '../../widgets/whatsapp_icon.dart';
import '../../widgets/permission_gate.dart';
import '../../utils/permissions.dart';
import '../../models/customer.dart';
import '../../providers/garage_provider.dart';
import '../../theme/app_palette.dart';
import '../../utils/contact_actions.dart';
import '../../utils/date_formatter.dart';
import '../../utils/phone_format.dart';
import '../../widgets/filter_chips_bar.dart';
import '../../utils/currency_formatter.dart';
import '../../widgets/empty_state_widget.dart';
import '../../widgets/gradient_button.dart';
import '../../widgets/premium_widgets.dart';
import '../../widgets/search_bar_widget.dart';
import '../vehicles/vehicle_selection_screen.dart';
import 'add_customer_screen.dart';
import 'customer_detail_screen.dart';
import '../../theme/app_text.dart';
import '../../widgets/nav_bar_inset.dart';
import '../../widgets/garage_refresh.dart';

class CustomersListScreen extends StatefulWidget {
  final bool isSelectionMode;
  final VehicleTargetAction targetAction;

  /// Selection mode only: pop with the tapped [Customer] instead of chaining
  /// into vehicle selection and [targetAction]. Used by pickers that collect
  /// customer and vehicle themselves (the Home "Start work" card).
  final bool returnCustomer;

  const CustomersListScreen({
    super.key,
    this.isSelectionMode = false,
    this.targetAction = VehicleTargetAction.createJobCard,
    this.returnCustomer = false,
  });

  @override
  State<CustomersListScreen> createState() => _CustomersListScreenState();
}

class _CustomersListScreenState extends State<CustomersListScreen> {
  final _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _onCustomerSelected(Customer customer) {
    if (widget.isSelectionMode && widget.returnCustomer) {
      Navigator.pop(context, customer);
    } else if (widget.isSelectionMode) {
      // One vehicle: nothing to choose, go straight to the job/estimate/bill.
      final vehicles = context.read<GarageProvider>().getVehiclesForCustomer(
        customer.id,
      );
      if (vehicles.length == 1 &&
          widget.targetAction != VehicleTargetAction.viewOnly) {
        openVehicleTarget(
          context,
          customer: customer,
          vehicle: vehicles.first,
          action: widget.targetAction,
        );
        return;
      }
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => VehicleSelectionScreen(
            customer: customer,
            targetAction: widget.targetAction,
          ),
        ),
      );
    } else {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => CustomerDetailScreen(customer: customer),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<GarageProvider>(context);
    final customers = provider.searchCustomers(_searchQuery);
    final palette = context.palette;

    return Scaffold(
      backgroundColor: palette.background,
      appBar: widget.isSelectionMode
          ? AppBar(
              title: Text(
                'Select customer',
                style: AppFonts.display(
                  fontSize: AppText.title,
                  fontWeight: FontWeight.w700,
                ),
              ),
            )
          : tabScreenAppBar(context, 'Customers'),
      // Empty list: its empty state already has the Add button.
      floatingActionButton: provider.customers.isEmpty
          ? null
          : AboveNavBar(
              child: PermissionGate(
                permission: Permissions.customersManage,
                child: GradientFloatingActionButton(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const AddCustomerScreen(),
                      ),
                    );
                  },
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('New customer'),
                ),
              ),
            ),
      body: Column(
        children: [
          // Search Header
          Padding(
            padding: const EdgeInsets.all(16),
            child: CustomSearchBar(
              controller: _searchController,
              hintText: 'Search by name, phone, or vehicle plate...',
              onChanged: (val) => setState(() => _searchQuery = val),
            ),
          ),

          // Count bar
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                widget.isSelectionMode
                    ? switch (widget.targetAction) {
                        VehicleTargetAction.createInvoice =>
                          'Choose the customer for this bill',
                        VehicleTargetAction.createQuotation =>
                          'Choose the customer for this estimate',
                        _ => 'Choose the customer for this job',
                      }
                    : '${customers.length} customer${customers.length == 1 ? '' : 's'}',
                style: AppFonts.body(
                  fontSize: AppText.caption,
                  color: palette.textSecondary,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),

          // Customer Cards List
          Expanded(
            child: GarageRefresh(
              child: customers.isEmpty
                  ? EmptyStateWidget(
                      icon: Icons.people_outline_rounded,
                      title: 'No customers found',
                      description: _searchQuery.isEmpty
                          ? 'Your customer list is empty. Add your first customer.'
                          : 'No results found for "$_searchQuery". Try another search term.',
                      buttonText: 'New customer',
                      onButtonPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const AddCustomerScreen(),
                          ),
                        );
                      },
                    )
                  : ListView.separated(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
                      itemCount: customers.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final customer = customers[index];
                        final vehicles = provider.getVehiclesForCustomer(
                          customer.id,
                        );
                        final due = provider.getCustomerOutstandingBalance(
                          customer.id,
                        );
                        DateTime? lastVisit;
                        for (final j in provider.jobCards) {
                          if (j.customerId != customer.id) continue;
                          if (lastVisit == null ||
                              j.createdAt.isAfter(lastVisit)) {
                            lastVisit = j.createdAt;
                          }
                        }
                        return PremiumCard(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          onTap: () => _onCustomerSelected(customer),
                          child: Row(
                            children: [
                              // Initial avatar, like the Quick bill picker.
                              CircleAvatar(
                                radius: 22,
                                backgroundColor: palette.primary.withValues(
                                  alpha: 0.10,
                                ),
                                child: Text(
                                  customer.name.trim().isEmpty
                                      ? '?'
                                      : customer.name.trim()[0].toUpperCase(),
                                  style: AppFonts.body(
                                    fontSize: AppText.subtitle,
                                    fontWeight: FontWeight.w700,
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
                                      customer.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppFonts.body(
                                        fontSize: AppText.body,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      [
                                        formatPhone(customer.phone),
                                        if (lastVisit != null)
                                          'Last visit ${AppDateFormatter.formatShortDate(lastVisit)}',
                                      ].join(' · '),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppFonts.body(
                                        fontSize: AppText.caption,
                                        color: palette.textSecondary,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    // Plates as small chips so they scan
                                    // like number plates, not body text.
                                    if (vehicles.isEmpty)
                                      Text(
                                        'No vehicle',
                                        style: AppFonts.body(
                                          fontSize: AppText.label,
                                          color: palette.textMuted,
                                        ),
                                      )
                                    else
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 4,
                                        children: [
                                          for (final v in vehicles.take(3))
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 8,
                                                    vertical: 3,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: palette.cardAlt,
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                                border: Border.all(
                                                  color: palette.border,
                                                ),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    Icons
                                                        .directions_car_filled_rounded,
                                                    size: 12,
                                                    color:
                                                        palette.textSecondary,
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Flexible(
                                                    child: Text(
                                                      v.registrationNumber,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: AppFonts.body(
                                                        fontSize: AppText.label,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                        color:
                                                            palette.textPrimary,
                                                        letterSpacing: 0.4,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          if (vehicles.length > 3)
                                            Text(
                                              '+${vehicles.length - 3}',
                                              style: AppFonts.body(
                                                fontSize: AppText.label,
                                                color: palette.textMuted,
                                              ),
                                            ),
                                        ],
                                      ),
                                  ],
                                ),
                              ),
                              if (widget.isSelectionMode) ...[
                                if (due > 0) ...[
                                  const SizedBox(width: 8),
                                  DueAmountChip(
                                    '${CurrencyFormatter.formatExact(due)} due',
                                  ),
                                ],
                                const SizedBox(width: 4),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  color: palette.textMuted,
                                ),
                              ] else
                                // Due amount over quick contact buttons:
                                // calling a customer is the most common
                                // reason to open this list.
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    if (due > 0) ...[
                                      DueAmountChip(
                                        '${CurrencyFormatter.formatExact(due)} due',
                                      ),
                                      const SizedBox(height: 6),
                                    ],
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        _ContactButton(
                                          icon: const Icon(Icons.call_rounded),
                                          tooltip: 'Call ${customer.name}',
                                          color: palette.paid,
                                          onTap: () => ContactActions.call(
                                            context,
                                            customer.phone,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        _ContactButton(
                                          icon: const WhatsAppIcon(),
                                          tooltip: 'WhatsApp ${customer.name}',
                                          color: whatsAppGreenDark,
                                          onTap: () => ContactActions.whatsapp(
                                            context,
                                            customer.effectiveWhatsApp,
                                            message: ContactActions.greeting(
                                              customerName: customer.name,
                                              garageName: provider.profile.name,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Small round call / WhatsApp button on a customer row.
class _ContactButton extends StatelessWidget {
  const _ContactButton({
    required this.icon,
    required this.tooltip,
    required this.color,
    required this.onTap,
  });

  final Widget icon;
  final String tooltip;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: color.withValues(alpha: 0.12),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 40,
            height: 40,
            child: Center(
              child: IconTheme(
                data: IconThemeData(color: color, size: 20),
                child: icon,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
