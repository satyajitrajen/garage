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
import '../../widgets/filter_chips_bar.dart';
import '../../widgets/premium_widgets.dart';
import '../../theme/app_palette.dart';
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

class _QuotationsListScreenState extends State<QuotationsListScreen> {
  QuotationStatus? _filter;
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
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  static const _labels = {
    QuotationStatus.sent: 'Sent',
    QuotationStatus.approved: 'Approved',
    QuotationStatus.converted: 'Converted',
    QuotationStatus.draft: 'Drafts',
    QuotationStatus.rejected: 'Declined',
  };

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
      appBar: tabScreenAppBar(context, 'Estimates'),
      // Empty list: its empty state already has the Add button.
      floatingActionButton: provider.quotations.isEmpty
          ? null
          : PermissionGate(
              permission: Permissions.quotationsManage,
              child: GradientFloatingActionButton(
                onPressed: _createNewQuotation,
                icon: const Icon(Icons.add_rounded),
                label: const Text('New estimate'),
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
          // Same filter chips as Jobs and Bills; empty statuses are hidden.
          FilterChipsBar<QuotationStatus>(
            selected: _filter,
            onSelected: (v) => setState(() => _filter = v),
            options: [
              for (final f in _tabFilters)
                FilterOption(
                  f == null ? 'All' : _labels[f]!,
                  f,
                  provider.quotations
                      .where((q) => f == null || q.status == f)
                      .length,
                ),
            ],
          ),
          const SizedBox(height: 4),
          Expanded(
            child: GarageRefresh(
              child: _buildQuotationsList(provider, _filter),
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
        title: 'No estimates found',
        description: filter != null
            ? 'No estimates with status "${filter.displayName}".'
            : 'No estimates created yet. Create an estimate for your customers.',
        // Only offered when there are none at all, not on an empty status
        // tab or search (the FAB still creates one).
        buttonText: filter == null && _searchQuery.trim().isEmpty
            ? 'New estimate'
            : null,
        onButtonPressed: _createNewQuotation,
      );
    }

    final palette = context.palette;
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 120),
      itemCount: filtered.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final quote = filtered[index];
        final customer = provider.getCustomerById(quote.customerId);
        final vehicle = provider.getVehicleById(quote.vehicleId);
        // Same card as the Bills list: number/date + status, then the
        // customer with the amount, then the vehicle and validity.
        return PremiumCard(
          padding: const EdgeInsets.all(14),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => QuotationDetailScreen(quotationId: quote.id),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${quote.quotationNumber} · ${AppDateFormatter.formatDate(quote.createdAt)}',
                      style: AppFonts.body(
                        fontSize: AppText.label,
                        color: palette.textMuted,
                      ),
                    ),
                  ),
                  StatusBadge.fromQuotationStatus(quote.status),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Expanded(
                    child: Text(
                      customer?.name ?? 'Customer',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppFonts.body(
                        fontSize: AppText.body,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    CurrencyFormatter.formatExact(quote.grandTotal),
                    style: AppFonts.figure(fontSize: AppText.title),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                [
                  vehicle?.registrationNumber,
                  vehicle?.displayName,
                  'Valid ${quote.validityDays} days',
                ].whereType<String>().join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppFonts.body(
                  fontSize: AppText.caption,
                  color: palette.textSecondary,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
