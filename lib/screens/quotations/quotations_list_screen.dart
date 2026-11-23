import 'package:flutter/material.dart';
import 'package:garage_manager/theme/app_fonts.dart';
import 'package:provider/provider.dart';
import '../../widgets/permission_gate.dart';
import '../../utils/permissions.dart';
import '../../models/quotation.dart';
import '../../providers/garage_provider.dart';
import '../../utils/currency_formatter.dart';
import '../../utils/date_formatter.dart';
import '../../widgets/empty_state_widget.dart';
import '../../widgets/gradient_button.dart';
import '../../widgets/search_bar_widget.dart';
import '../../widgets/list_row.dart';
import '../../widgets/status_badge.dart';
import '../customers/customers_list_screen.dart';
import '../vehicles/vehicle_selection_screen.dart';
import 'quotation_detail_screen.dart';
import '../../theme/app_text.dart';
import '../../widgets/garage_refresh.dart';

class QuotationsListScreen extends StatefulWidget {
  const QuotationsListScreen({super.key});

  @override
  State<QuotationsListScreen> createState() => _QuotationsListScreenState();
}

class _QuotationsListScreenState extends State<QuotationsListScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final _searchController = TextEditingController();
  String _searchQuery = '';

  final List<QuotationStatus?> _tabFilters = [
    null, // All
    QuotationStatus.sent,
    QuotationStatus.approved,
    QuotationStatus.converted,
    QuotationStatus.draft,
    QuotationStatus.rejected,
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

  void _createNewQuotation() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const CustomersListScreen(
          isSelectionMode: true,
          targetAction: VehicleTargetAction.createQuotation,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<GarageProvider>(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Estimates',
          style: AppFonts.body(fontWeight: FontWeight.w700),
        ),
      ),
      // Empty list: its empty state already has the Add button.
      floatingActionButton: provider.quotations.isEmpty
          ? null
          : PermissionGate(
              permission: Permissions.quotationsManage,
              child: GradientFloatingActionButton(
                onPressed: _createNewQuotation,
                icon: const Icon(Icons.add_rounded),
                label: const Text('New Estimate'),
              ),
            ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: CustomSearchBar(
              controller: _searchController,
              hintText: 'Search by EST#, customer, plate...',
              onChanged: (val) => setState(() => _searchQuery = val),
            ),
          ),
          TabBar(
            controller: _tabController,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            // Same type scale and counts as the Jobs and Bills tabs.
            labelStyle: AppFonts.body(
              fontWeight: FontWeight.w700,
              fontSize: AppText.caption,
            ),
            unselectedLabelStyle: AppFonts.body(
              fontWeight: FontWeight.w500,
              fontSize: AppText.caption,
            ),
            tabs: [
              for (final (label, status) in [
                ('All', null),
                ('Sent', QuotationStatus.sent),
                ('Approved', QuotationStatus.approved),
                ('Converted', QuotationStatus.converted),
                ('Drafts', QuotationStatus.draft),
                ('Rejected', QuotationStatus.rejected),
              ])
                Tab(
                  text:
                      '$label (${provider.quotations.where((q) => status == null || q.status == status).length})',
                ),
            ],
          ),
          Expanded(
            child: GarageRefresh(
              child: TabBarView(
                controller: _tabController,
                children: _tabFilters.map((filter) {
                  return _buildQuotationsList(provider, filter);
                }).toList(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuotationsList(
    GarageProvider provider,
    QuotationStatus? filter,
  ) {
    final filtered = provider.quotations.where((q) {
      if (filter != null && q.status != filter) return false;

      if (_searchQuery.isNotEmpty) {
        final query = _searchQuery.toLowerCase().trim();
        final qMatches = q.quotationNumber.toLowerCase().contains(query);
        final customer = provider.getCustomerById(q.customerId);
        final vehicle = provider.getVehicleById(q.vehicleId);

        final custMatches =
            customer?.name.toLowerCase().contains(query) ?? false;
        final vehMatches =
            vehicle?.registrationNumber.toLowerCase().contains(query) ?? false;

        return qMatches || custMatches || vehMatches;
      }
      return true;
    }).toList();

    if (filtered.isEmpty) {
      return EmptyStateWidget(
        icon: Icons.description_outlined,
        title: 'No Estimates Found',
        description: filter != null
            ? 'No estimates with status "${filter.displayName}".'
            : 'No estimates created yet. Create an estimate for your customers.',
        // Only offered when there are none at all, not on an empty status
        // tab or search (the FAB still creates one).
        buttonText: filter == null && _searchQuery.trim().isEmpty
            ? 'Create Estimate'
            : null,
        onButtonPressed: _createNewQuotation,
      );
    }

    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(top: 8, bottom: 120),
      itemCount: filtered.length,
      separatorBuilder: (_, _) => const RowDivider(),
      itemBuilder: (context, index) {
        final quote = filtered[index];
        final customer = provider.getCustomerById(quote.customerId);
        final vehicle = provider.getVehicleById(quote.vehicleId);
        return ListRow(
          overline:
              '${quote.quotationNumber} · ${AppDateFormatter.formatDate(quote.createdAt)}',
          title: customer?.name ?? 'Customer',
          subtitle: [
            vehicle?.registrationNumber,
            vehicle?.displayName,
          ].whereType<String>().join(' · '),
          detail: 'Valid ${quote.validityDays} days',
          trailingTop: RowAmount(CurrencyFormatter.format(quote.grandTotal)),
          trailingBottom: StatusBadge.fromQuotationStatus(quote.status),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => QuotationDetailScreen(quotationId: quote.id),
            ),
          ),
        );
      },
    );
  }
}
