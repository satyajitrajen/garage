import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../widgets/permission_gate.dart';
import '../../utils/permissions.dart';
import '../../models/job_card.dart';
import '../../providers/garage_provider.dart';
import '../../theme/app_palette.dart';
import '../../widgets/empty_state_widget.dart';
import '../../widgets/gradient_button.dart';
import '../../widgets/filter_chips_bar.dart';
import '../../widgets/job_list_card.dart';
import '../../widgets/search_bar_widget.dart';
import '../customers/customers_list_screen.dart';
import '../vehicles/vehicle_selection_screen.dart';
import 'job_card_detail_screen.dart';
import '../../widgets/nav_bar_inset.dart';
import '../../widgets/garage_refresh.dart';

class JobCardsListScreen extends StatefulWidget {
  const JobCardsListScreen({super.key});

  @override
  State<JobCardsListScreen> createState() => _JobCardsListScreenState();
}

class _JobCardsListScreenState extends State<JobCardsListScreen> {
  JobStatus? _filter;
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
  void dispose() {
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

  static const _labels = {
    JobStatus.inProgress: 'In progress',
    JobStatus.inspection: 'Inspection',
    JobStatus.waitingParts: 'Waiting',
    JobStatus.readyForDelivery: 'Ready',
    JobStatus.delivered: 'Delivered',
  };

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
      appBar: tabScreenAppBar(context, 'Jobs'),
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
          FilterChipsBar<JobStatus>(
            selected: _filter,
            onSelected: (v) => setState(() => _filter = v),
            options: [
              for (final f in _tabFilters)
                FilterOption(
                  f == null ? 'All' : _labels[f]!,
                  f,
                  _countFor(provider, f),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Expanded(
            child: GarageRefresh(child: _buildJobCardList(provider, _filter)),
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
        // Only the "no jobs at all" state offers New job; an empty status tab
        // or search isn't a prompt to create one (the FAB is still there).
        buttonText: filterStatus == null && _searchQuery.trim().isEmpty
            ? 'New job'
            : null,
        onButtonPressed: _createNewJobCard,
      );
    }

    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 120),
      itemCount: filtered.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final jc = filtered[index];
        final customer = provider.getCustomerById(jc.customerId);
        final vehicle = provider.getVehicleById(jc.vehicleId);
        return JobListCard(
          job: jc,
          vehicle: vehicle,
          customer: customer,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => JobCardDetailScreen(jobCardId: jc.id),
            ),
          ),
        );
      },
    );
  }
}
