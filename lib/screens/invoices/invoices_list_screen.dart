import 'package:flutter/material.dart';
import 'package:garage_manager/theme/app_fonts.dart';
import 'package:provider/provider.dart';
import '../../widgets/permission_gate.dart';
import '../../utils/permissions.dart';
import '../../models/invoice.dart';
import '../../providers/garage_provider.dart';
import '../../theme/app_palette.dart';
import '../../utils/currency_formatter.dart';
import '../../utils/date_formatter.dart';
import '../../widgets/empty_state_widget.dart';
import '../../widgets/gradient_button.dart';
import '../../widgets/premium_widgets.dart';
import '../../widgets/search_bar_widget.dart';
import '../../widgets/status_badge.dart';
import '../customers/customers_list_screen.dart';
import '../vehicles/vehicle_selection_screen.dart';
import 'invoice_preview_screen.dart';
import '../../theme/app_text.dart';
import '../../widgets/nav_bar_inset.dart';
import '../../widgets/garage_refresh.dart';

class InvoicesListScreen extends StatefulWidget {
  const InvoicesListScreen({super.key});

  @override
  State<InvoicesListScreen> createState() => _InvoicesListScreenState();
}

class _InvoicesListScreenState extends State<InvoicesListScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final _searchController = TextEditingController();
  String _searchQuery = '';

  final List<InvoiceStatus?> _tabFilters = [
    null, // All
    InvoiceStatus.paid,
    InvoiceStatus.partial,
    InvoiceStatus.pending,
    InvoiceStatus.cancelled,
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _tabFilters.length, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _createNewInvoice() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const CustomersListScreen(
          isSelectionMode: true,
          targetAction: VehicleTargetAction.createInvoice,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<GarageProvider>(context);
    final palette = context.palette;

    final totalInvoiced = provider.invoices
        .where((inv) => inv.status != InvoiceStatus.cancelled)
        .fold(0.0, (sum, inv) => sum + inv.grandTotal);
    final totalCollected = provider.invoices.fold(
      0.0,
      (sum, inv) => sum + inv.totalPaidAmount,
    );
    final totalPending = provider.totalPendingPayments;

    return Scaffold(
      appBar: AppBar(
        title: Text('Bills', style: AppFonts.body(fontWeight: FontWeight.w700)),
      ),
      // Empty list: its empty state already has the Add button.
      floatingActionButton: provider.invoices.isEmpty
          ? null
          : AboveNavBar(
              child: PermissionGate(
                permission: Permissions.invoicesManage,
                child: GradientFloatingActionButton(
                  onPressed: _createNewInvoice,
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('New bill'),
                ),
              ),
            ),
      backgroundColor: palette.background,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Row(
              children: [
                PremiumStatTile(
                  label: 'Billed',
                  value: CurrencyFormatter.format(totalInvoiced),
                  icon: Icons.receipt_long_outlined,
                  iconColor: palette.primary,
                  iconBg: palette.primary.withValues(alpha: 0.10),
                  valueColor: palette.textPrimary,
                ),
                const SizedBox(width: 8),
                PremiumStatTile(
                  label: 'Collected',
                  value: CurrencyFormatter.format(totalCollected),
                  icon: Icons.payments_outlined,
                  iconColor: palette.paid,
                  iconBg: palette.paid.withValues(alpha: 0.12),
                  valueColor: palette.paid,
                ),
                const SizedBox(width: 8),
                PremiumStatTile(
                  label: 'Due',
                  value: CurrencyFormatter.format(totalPending),
                  icon: Icons.groups_outlined,
                  iconColor: palette.pending,
                  iconBg: palette.pending.withValues(alpha: 0.12),
                  valueColor: palette.pending,
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: CustomSearchBar(
              controller: _searchController,
              hintText: 'Search by bill #, customer, plate...',
              onChanged: (val) => setState(() => _searchQuery = val),
            ),
          ),
          TabBar(
            controller: _tabController,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelStyle: AppFonts.body(
              fontWeight: FontWeight.w700,
              fontSize: AppText.caption,
            ),
            tabs: [
              Tab(text: 'All Bills (${provider.invoices.length})'),
              Tab(
                text:
                    'Paid (${provider.invoices.where((i) => i.status == InvoiceStatus.paid).length})',
              ),
              Tab(
                text:
                    'Partial (${provider.invoices.where((i) => i.status == InvoiceStatus.partial).length})',
              ),
              Tab(
                text:
                    'Pending (${provider.invoices.where((i) => i.status == InvoiceStatus.pending).length})',
              ),
              Tab(
                text:
                    'Cancelled (${provider.invoices.where((i) => i.status == InvoiceStatus.cancelled).length})',
              ),
            ],
          ),

          // Invoices List View
          Expanded(
            child: GarageRefresh(
              child: TabBarView(
                controller: _tabController,
                children: _tabFilters.map((filter) {
                  return _buildInvoicesList(provider, filter);
                }).toList(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInvoicesList(GarageProvider provider, InvoiceStatus? filter) {
    final palette = context.palette;
    final filtered = provider.invoices.where((inv) {
      if (filter != null && inv.status != filter) return false;

      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase().trim();
        final invMatches = inv.invoiceNumber.toLowerCase().contains(q);
        final customer = provider.getCustomerById(inv.customerId);
        final vehicle = provider.getVehicleById(inv.vehicleId);

        final custMatches = customer?.name.toLowerCase().contains(q) ?? false;
        final vehMatches =
            vehicle?.registrationNumber.toLowerCase().contains(q) ?? false;

        return invMatches || custMatches || vehMatches;
      }
      return true;
    }).toList();

    if (filtered.isEmpty) {
      return EmptyStateWidget(
        icon: Icons.receipt_long_outlined,
        title: 'No bills found',
        description: filter != null
            ? 'No bills with status "${filter.displayName}".'
            : 'No bills yet. Create a bill for serviced vehicles.',
        buttonText: 'New bill',
        onButtonPressed: _createNewInvoice,
      );
    }

    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 120),
      itemCount: filtered.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final inv = filtered[index];
        final customer = provider.getCustomerById(inv.customerId);
        final vehicle = provider.getVehicleById(inv.vehicleId);
        final open =
            inv.balanceDue > 0 && inv.status != InvoiceStatus.cancelled;

        return PremiumCard(
          padding: const EdgeInsets.all(14),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => InvoicePreviewScreen(invoiceId: inv.id),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${inv.invoiceNumber} · ${AppDateFormatter.formatDate(inv.invoiceDate)}',
                      style: AppFonts.body(
                        fontSize: AppText.label,
                        color: palette.textMuted,
                      ),
                    ),
                  ),
                  open
                      ? DueAmountChip(
                          inv.isOverdue
                              ? 'Overdue'
                              : '${CurrencyFormatter.format(inv.balanceDue)} due',
                        )
                      : StatusBadge.fromInvoiceStatus(inv.status),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                customer?.name ?? 'Customer',
                style: AppFonts.body(
                  fontSize: AppText.body,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                [
                  vehicle?.registrationNumber,
                  vehicle?.displayName,
                ].whereType<String>().join(' · '),
                style: AppFonts.body(
                  fontSize: AppText.caption,
                  color: palette.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: Text(
                  CurrencyFormatter.format(inv.grandTotal),
                  style: AppFonts.display(
                    fontSize: AppText.title,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
