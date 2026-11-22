import 'package:flutter/material.dart';
import 'package:garage_manager/theme/app_fonts.dart';
import 'package:provider/provider.dart';
import '../../widgets/permission_gate.dart';
import '../../utils/permissions.dart';
import '../../models/job_card.dart';
import '../../providers/garage_provider.dart';
import '../../utils/currency_formatter.dart';
import '../../utils/date_formatter.dart';
import '../../theme/app_palette.dart';
import '../../widgets/empty_state_widget.dart';
import '../../widgets/gradient_button.dart';
import '../../widgets/premium_widgets.dart';
import '../../widgets/search_bar_widget.dart';
import '../../widgets/status_badge.dart';
import '../customers/customers_list_screen.dart';
import '../vehicles/vehicle_selection_screen.dart';
import 'job_card_detail_screen.dart';
import '../../theme/app_text.dart';
import '../../widgets/nav_bar_inset.dart';
import '../../widgets/garage_refresh.dart';

class JobCardsListScreen extends StatefulWidget {
  const JobCardsListScreen({super.key});

  @override
  State<JobCardsListScreen> createState() => _JobCardsListScreenState();
}

class _JobCardsListScreenState extends State<JobCardsListScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final _searchController = TextEditingController();
  String _searchQuery = '';

  final List<JobStatus?> _tabFilters = [
    null, // All
    JobStatus.inProgress,
    JobStatus.inspection,
    JobStatus.waitingParts,
    JobStatus.readyForDelivery,
    JobStatus.delivered,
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

  void _createNewJobCard() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const CustomersListScreen(
          isSelectionMode: true,
          targetAction: VehicleTargetAction.createJobCard,
        ),
      ),
    );
  }

  int _countFor(GarageProvider provider, JobStatus? status) {
    if (status == null) return provider.jobCards.length;
    return provider.jobCards.where((j) => j.status == status).length;
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<GarageProvider>(context);
    final palette = context.palette;

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        title: Text(
          'Jobs',
          style: AppFonts.display(fontWeight: FontWeight.w700),
        ),
      ),
      floatingActionButton: provider.jobCards.isEmpty
          ? null
          : AboveNavBar(
              child: PermissionGate(
                permission: Permissions.jobcardsManage,
                child: GradientFloatingActionButton(
                  onPressed: _createNewJobCard,
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('New job'),
                ),
              ),
            ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: CustomSearchBar(
              controller: _searchController,
              hintText: 'Search by JC#, vehicle plate, or customer...',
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
            unselectedLabelStyle: AppFonts.body(
              fontWeight: FontWeight.w500,
              fontSize: AppText.caption,
            ),
            tabs: [
              Tab(text: 'All Jobs (${_countFor(provider, null)})'),
              Tab(
                text:
                    'In Progress (${_countFor(provider, JobStatus.inProgress)})',
              ),
              Tab(
                text:
                    'Inspection (${_countFor(provider, JobStatus.inspection)})',
              ),
              Tab(
                text:
                    'Waiting (${_countFor(provider, JobStatus.waitingParts)})',
              ),
              Tab(
                text:
                    'Ready (${_countFor(provider, JobStatus.readyForDelivery)})',
              ),
              Tab(
                text: 'Delivered (${_countFor(provider, JobStatus.delivered)})',
              ),
            ],
          ),
          Expanded(
            child: GarageRefresh(
              child: TabBarView(
                controller: _tabController,
                children: _tabFilters.map((filterStatus) {
                  return _buildJobCardList(provider, filterStatus);
                }).toList(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildJobCardList(GarageProvider provider, JobStatus? filterStatus) {
    final filtered = provider.jobCards.where((jc) {
      if (filterStatus != null && jc.status != filterStatus) return false;

      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase().trim();
        final jcMatches = jc.jobCardNumber.toLowerCase().contains(q);
        final vehicle = provider.getVehicleById(jc.vehicleId);
        final customer = provider.getCustomerById(jc.customerId);

        final vehicleMatches =
            vehicle?.registrationNumber.toLowerCase().contains(q) ?? false;
        final customerMatches =
            customer?.name.toLowerCase().contains(q) ?? false;

        return jcMatches || vehicleMatches || customerMatches;
      }
      return true;
    }).toList();

    if (filtered.isEmpty) {
      return EmptyStateWidget(
        icon: Icons.assignment_outlined,
        title: 'No jobs found',
        description: _searchQuery.trim().isNotEmpty
            ? 'No jobs match "${_searchQuery.trim()}".'
            : filterStatus != null
            ? 'No vehicles currently matching status "${filterStatus.displayName}".'
            : 'No jobs yet.',
        buttonText: 'New job',
        onButtonPressed: _createNewJobCard,
      );
    }

    final palette = context.palette;
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 120),
      itemCount: filtered.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final jc = filtered[index];
        final customer = provider.getCustomerById(jc.customerId);
        final vehicle = provider.getVehicleById(jc.vehicleId);
        final open =
            jc.status != JobStatus.delivered &&
            jc.status != JobStatus.cancelled;
        final late = open && jc.promisedDeliveryDate.isBefore(DateTime.now());

        return PremiumCard(
          padding: const EdgeInsets.all(12),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => JobCardDetailScreen(jobCardId: jc.id),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const VehicleThumb(size: 58),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            jc.jobCardNumber,
                            style: AppFonts.body(
                              fontSize: AppText.label,
                              color: palette.textMuted,
                            ),
                          ),
                        ),
                        StatusBadge.fromJobStatus(jc.status),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      vehicle?.registrationNumber ?? 'Unknown vehicle',
                      style: AppFonts.body(
                        fontSize: AppText.body,
                        fontWeight: FontWeight.w700,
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
                        fontSize: AppText.caption,
                        color: palette.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            open
                                ? (late
                                      ? 'Late · ${AppDateFormatter.formatRelative(jc.promisedDeliveryDate)}'
                                      : AppDateFormatter.formatRelative(
                                          jc.promisedDeliveryDate,
                                        ))
                                : AppDateFormatter.formatShortDate(
                                    jc.promisedDeliveryDate,
                                  ),
                            style: AppFonts.body(
                              fontSize: AppText.label,
                              color: late ? palette.absent : palette.textMuted,
                            ),
                          ),
                        ),
                        if (jc.items.isNotEmpty)
                          Text(
                            CurrencyFormatter.format(jc.grandTotal),
                            style: AppFonts.display(
                              fontSize: AppText.body,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
