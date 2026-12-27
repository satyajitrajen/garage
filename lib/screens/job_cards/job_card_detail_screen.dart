import 'package:flutter/material.dart';
import 'package:garage_manager/theme/app_fonts.dart';
import 'package:provider/provider.dart';
import '../../widgets/gst_widgets.dart';
import '../../widgets/whatsapp_icon.dart';
import '../../models/job_card.dart';
import '../../models/maintenance_item.dart';
import '../../models/vehicle.dart';
import '../../providers/garage_provider.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_palette.dart';
import '../../models/invoice.dart';
import '../../utils/app_snack_bar.dart';
import '../../utils/contact_actions.dart';
import '../../utils/currency_formatter.dart';
import '../../utils/quantity_formatter.dart';
import '../../utils/date_formatter.dart';
import '../maintenance/add_maintenance_screen.dart';
import '../invoices/invoice_preview_screen.dart';
import 'create_job_card_screen.dart';
import '../../theme/app_text.dart';
import '../../utils/error_message.dart';
import '../../utils/grouped_number.dart';

class JobCardDetailScreen extends StatefulWidget {
  final String jobCardId;

  const JobCardDetailScreen({super.key, required this.jobCardId});

  @override
  State<JobCardDetailScreen> createState() => _JobCardDetailScreenState();
}

class _JobCardDetailScreenState extends State<JobCardDetailScreen> {
  /// A delivered or cancelled job card is closed: no more edits or item
  /// changes are allowed on it.
  bool _isJobActive(JobCard jobCard) =>
      jobCard.status != JobStatus.delivered &&
      jobCard.status != JobStatus.cancelled;

  bool _hasText(String? value) => value != null && value.trim().isNotEmpty;

  /// Opens the job card form in edit mode. The detail screen resolves the job
  /// card by id from the provider on every build, so the notifyListeners from
  /// the update refreshes everything shown here automatically. A billed job
  /// card passes [itemsLocked] so the editor keeps its items read-only too.
  Future<void> _editJobCard(
    JobCard jobCard, {
    required bool itemsLocked,
  }) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            CreateJobCardScreen(existing: jobCard, itemsLocked: itemsLocked),
      ),
    );
  }

  Future<void> _removeItem(JobCard jobCard, MaintenanceItem item) async {
    final provider = Provider.of<GarageProvider>(context, listen: false);
    try {
      await provider.removeItemFromJobCard(jobCard.id, item.id);
    } catch (e) {
      if (!mounted) return;
      showAppSnackBar(context, errorMessage(e), type: SnackBarType.error);
      return;
    }
    if (!mounted) return;
    showAppSnackBar(
      context,
      'Removed "${item.name}"',
      actionLabel: 'Undo',
      onAction: () async {
        try {
          await provider.addOrUpdateItemInJobCard(jobCard.id, item);
        } catch (e) {
          if (mounted) {
            showAppSnackBar(context, errorMessage(e), type: SnackBarType.error);
          }
        }
      },
    );
  }

  Future<void> _editWorkItems(JobCard jobCard) async {
    final updatedItems = await Navigator.push<List<MaintenanceItem>>(
      context,
      MaterialPageRoute(
        builder: (_) => AddMaintenanceScreen(
          initialItems: jobCard.items,
          title: 'Edit Job Card Items',
        ),
      ),
    );

    if (updatedItems == null || !mounted) return;
    final provider = Provider.of<GarageProvider>(context, listen: false);
    // Re-fetch: the job may have changed (e.g. been closed) while the items
    // editor was open; item changes on a delivered/cancelled job are blocked.
    final fresh = provider.getJobCardById(jobCard.id);
    if (fresh == null || !_isJobActive(fresh)) {
      showAppSnackBar(
        context,
        'This job card is closed; its work items can no longer be changed',
        type: SnackBarType.info,
      );
      return;
    }
    // Upsert each picked item through the provider: new ids append, known
    // ids replace in place (this is the same flow the create form uses).
    // Each item is guarded individually so one failing item surfaces an
    // error snack bar without aborting the rest of the batch.
    for (final item in updatedItems) {
      try {
        await provider.addOrUpdateItemInJobCard(jobCard.id, item);
      } catch (e) {
        if (!mounted) return;
        showAppSnackBar(context, errorMessage(e), type: SnackBarType.error);
      }
    }
  }

  Future<void> _changeStatus(JobCard jobCard, JobStatus newStatus) async {
    final provider = Provider.of<GarageProvider>(context, listen: false);
    try {
      await provider.updateJobStatus(jobCard.id, newStatus);
      if (!mounted) return;
      showAppSnackBar(
        context,
        'Status changed to ${newStatus.displayName}',
        type: SnackBarType.info,
      );
    } catch (e) {
      // API-path failures must surface as feedback, not as an unhandled
      // async exception that leaves the status silently unchanged.
      if (!mounted) return;
      showAppSnackBar(context, errorMessage(e), type: SnackBarType.error);
    }
  }

  /// The main path a job moves along. Waiting Parts is a pause inside
  /// "In progress", and Cancelled is an exit, so neither is a step here.
  static const _stages = [
    JobStatus.received,
    JobStatus.inspection,
    JobStatus.inProgress,
    JobStatus.readyForDelivery,
    JobStatus.delivered,
  ];

  static const _stageLabels = [
    'Received',
    'Inspection',
    'Work',
    'Ready',
    'Delivered',
  ];

  /// The single forward action for the current status, or null when the
  /// job is closed.
  (String, JobStatus)? _nextStep(JobStatus status) => switch (status) {
    JobStatus.received => ('Start inspection', JobStatus.inspection),
    JobStatus.inspection => ('Start work', JobStatus.inProgress),
    JobStatus.inProgress => ('Mark ready', JobStatus.readyForDelivery),
    JobStatus.waitingParts => (
      'Parts arrived — resume work',
      JobStatus.inProgress,
    ),
    JobStatus.readyForDelivery => ('Mark delivered', JobStatus.delivered),
    JobStatus.delivered || JobStatus.cancelled => null,
  };

  Future<void> _pickStatus(JobCard jobCard) async {
    final picked = await showModalBottomSheet<JobStatus>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final status in JobStatus.values)
                ListTile(
                  title: Text(status.displayName),
                  leading: Icon(
                    status == jobCard.status
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_off_rounded,
                    color: status == JobStatus.cancelled
                        ? ctx.palette.absent
                        : null,
                  ),
                  onTap: () => Navigator.pop(ctx, status),
                ),
            ],
          ),
        ),
      ),
    );
    if (picked != null && picked != jobCard.status && mounted) {
      await _changeStatus(jobCard, picked);
    }
  }

  Widget _buildStatusCard(JobCard jobCard, AppPalette palette) {
    final status = jobCard.status;
    final cancelled = status == JobStatus.cancelled;
    // Waiting Parts shows as the "In progress" step, flagged below.
    final stageIndex = _stages.indexOf(
      status == JobStatus.waitingParts ? JobStatus.inProgress : status,
    );
    final next = _nextStep(status);
    return SizedBox(
      width: double.infinity,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      status.displayName,
                      style: AppFonts.body(
                        fontSize: AppText.subtitle,
                        fontWeight: FontWeight.w700,
                        color: cancelled ? palette.absent : palette.textPrimary,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => _pickStatus(jobCard),
                    child: const Text('Change status'),
                  ),
                ],
              ),
              if (!cancelled) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    for (var i = 0; i < _stages.length; i++) ...[
                      if (i > 0) const SizedBox(width: 4),
                      Expanded(
                        child: Container(
                          height: 6,
                          decoration: BoxDecoration(
                            color: i <= stageIndex
                                ? palette.primary
                                : palette.border,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                // Name each stage under its segment so "where is this job"
                // reads at a glance.
                Row(
                  children: [
                    for (var i = 0; i < _stages.length; i++) ...[
                      if (i > 0) const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          _stageLabels[i],
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: AppFonts.body(
                            fontSize: AppText.micro + 1,
                            fontWeight: i == stageIndex
                                ? FontWeight.w800
                                : FontWeight.w500,
                            color: i == stageIndex
                                ? palette.primary
                                : i < stageIndex
                                ? palette.textSecondary
                                : palette.textMuted,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                if (status == JobStatus.waitingParts) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Paused — waiting for parts',
                    style: AppFonts.body(
                      fontSize: AppText.label,
                      fontWeight: FontWeight.w600,
                      color: palette.pending,
                    ),
                  ),
                ],
                if (next != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Next: ${next.$1}',
                    style: AppFonts.body(
                      fontSize: AppText.label,
                      color: palette.textMuted,
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _generateInvoice(JobCard jobCard) async {
    final provider = Provider.of<GarageProvider>(context, listen: false);
    if (jobCard.items.isEmpty) {
      showAppSnackBar(
        context,
        'Add at least one work item before invoicing this job card',
        type: SnackBarType.error,
      );
      return;
    }
    final existingInvoice = provider.invoices
        .where((inv) => inv.jobCardId == jobCard.id)
        .firstOrNull;
    try {
      final invoice =
          existingInvoice ?? await provider.createInvoiceFromJobCard(jobCard);
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => InvoicePreviewScreen(invoiceId: invoice.id),
        ),
      );
    } catch (e) {
      // Invoicing can fail on the API path (network, duplicate guard, etc.);
      // keep the user on this screen with an error instead of crashing.
      if (!mounted) return;
      showAppSnackBar(context, errorMessage(e), type: SnackBarType.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<GarageProvider>(context);
    final jobCard = provider.getJobCardById(widget.jobCardId);

    if (jobCard == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Job Card Details')),
        body: const Center(child: Text('Job card not found')),
      );
    }

    final customer = provider.getCustomerById(jobCard.customerId);
    final vehicle = provider.getVehicleById(jobCard.vehicleId);
    final staff = jobCard.assignedStaffId != null
        ? provider.getStaffById(jobCard.assignedStaffId!)
        : null;

    final existingInvoice = provider.invoices
        .where((inv) => inv.jobCardId == jobCard.id)
        .firstOrNull;
    // Once the job is billed, its work items are locked so they can no
    // longer diverge from the amounts printed on the invoice.
    final itemsLocked = existingInvoice != null;
    final palette = context.palette;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              jobCard.jobCardNumber,
              style: AppFonts.body(
                fontWeight: FontWeight.w700,
                fontSize: AppText.title,
              ),
            ),
            Text(
              'Created ${AppDateFormatter.formatDate(jobCard.createdAt)}',
              style: AppFonts.body(
                fontSize: AppText.label,
                color: palette.textMuted,
              ),
            ),
          ],
        ),
        actions: [
          if (_isJobActive(jobCard))
            // Labelled, so it isn't confused with "Edit items" below:
            // this edits the job's details (complaints, km, promise date).
            TextButton(
              // Same lock as the list-level item controls: once the job is
              // billed, the editor must not be able to rewrite its items.
              onPressed: () =>
                  _editJobCard(jobCard, itemsLocked: existingInvoice != null),
              child: const Text('Edit details'),
            ),
          const SizedBox(width: 4),
        ],
      ),
      // The next step and billing sit in a pinned bar, so the main action is
      // always on screen instead of below the fold.
      bottomNavigationBar: _buildActionBar(
        jobCard,
        existingInvoice,
        itemsLocked,
        palette,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Status: progress through the main stages plus one clear "next"
            // action; every other status (waiting parts, cancel, going back)
            // sits behind "Change status".
            _buildStatusCard(jobCard, palette),
            const SizedBox(height: 16),

            // Vehicle & Customer Overview Card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            vehicle?.registrationNumber ?? 'Vehicle',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppFonts.body(
                              fontSize: AppText.title,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: palette.cardAlt,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            vehicle?.fuelType.displayName ?? '',
                            style: AppFonts.body(
                              fontSize: AppText.label,
                              fontWeight: FontWeight.w600,
                              color: palette.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${vehicle?.displayName ?? ""} • ${customer?.name ?? ""}',
                            style: AppFonts.body(
                              fontSize: AppText.subtitle,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (customer != null &&
                            customer.phone.trim().isNotEmpty) ...[
                          IconButton.filledTonal(
                            tooltip: 'Call ${customer.name}',
                            onPressed: () =>
                                ContactActions.call(context, customer.phone),
                            icon: const Icon(Icons.call_rounded, size: 20),
                            style: IconButton.styleFrom(
                              foregroundColor: palette.paid,
                              backgroundColor: palette.paid.withValues(
                                alpha: 0.12,
                              ),
                            ),
                          ),
                          IconButton.filledTonal(
                            tooltip: 'WhatsApp ${customer.name}',
                            onPressed: () => ContactActions.whatsapp(
                              context,
                              customer.effectiveWhatsApp,
                              message: ContactActions.greeting(
                                customerName: customer.name,
                                garageName: provider.profile.name,
                              ),
                            ),
                            icon: const WhatsAppIcon(size: 20),
                            style: IconButton.styleFrom(
                              foregroundColor: whatsAppGreenDark,
                              backgroundColor: whatsAppGreen.withValues(
                                alpha: 0.14,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 12),
                    const Divider(),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: _buildInfoColumn(
                            'Odometer',
                            '${groupDigits(jobCard.kmReading)} km',
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: _buildInfoColumn(
                            'Fuel Level',
                            jobCard.fuelLevel,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: _buildInfoColumn(
                            'Mechanic',
                            staff?.name ?? 'Unassigned',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    // Red only when the promise is broken, amber when it is
                    // under two hours away; otherwise neutral, so red keeps
                    // meaning "act now".
                    Builder(
                      builder: (context) {
                        final open =
                            jobCard.status != JobStatus.delivered &&
                            jobCard.status != JobStatus.cancelled;
                        final left = jobCard.promisedDeliveryDate.difference(
                          DateTime.now(),
                        );
                        final late = open && left.isNegative;
                        final soon = open && !late && left.inMinutes < 120;
                        final color = late
                            ? palette.absent
                            : soon
                            ? palette.pending
                            : palette.textSecondary;
                        return Row(
                          children: [
                            Icon(
                              Icons.access_time_rounded,
                              size: 15,
                              color: color,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                '${late ? 'Late — promised' : 'Promised'}: ${AppDateFormatter.formatDateTime(jobCard.promisedDeliveryDate)}',
                                style: AppFonts.body(
                                  fontSize: AppText.caption,
                                  fontWeight: FontWeight.w600,
                                  color: color,
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                    if (_hasText(jobCard.estimatedCostNote)) ...[
                      const SizedBox(height: 8),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.description_rounded,
                            size: 15,
                            color: palette.primary,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Est. cost note: ${jobCard.estimatedCostNote}',
                              style: AppFonts.body(
                                fontSize: AppText.caption,
                                fontWeight: FontWeight.w600,
                                color: palette.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (jobCard.status == JobStatus.delivered &&
                        jobCard.completedAt != null) ...[
                      const SizedBox(height: 8),
                      // crossAxisAlignment matches the est-cost-note row above so
                      // a two-line completion timestamp aligns with its icon.
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.verified_rounded,
                            size: 15,
                            color: palette.paid,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Completed: ${AppDateFormatter.formatDateTime(jobCard.completedAt!)}',
                              style: AppFonts.body(
                                fontSize: AppText.caption,
                                fontWeight: FontWeight.w600,
                                color: palette.paid,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Complaints Section
            SizedBox(
              width: double.infinity,
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Complaints',
                        style: AppFonts.body(
                          fontSize: AppText.subtitle,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 10),
                      ...jobCard.customerComplaints.map((c) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.circle,
                                size: 6,
                                color: palette.textMuted,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  c,
                                  style: AppFonts.body(fontSize: AppText.body),
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ),
            ),

            // Inspection Checklist (captured data; hidden when none recorded)
            if (jobCard.inspectionChecklist.isNotEmpty) ...[
              const SizedBox(height: 16),
              Container(
                clipBehavior: Clip.antiAlias,
                // Background lives on the tile (not the box) so its ink
                // ripple stays visible. Same radius/border/shadow as the
                // other cards on this screen.
                decoration: BoxDecoration(
                  color: palette.card,
                  borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                  border: Border.all(color: palette.border),
                  boxShadow: AppDimens.cardShadow(palette.textPrimary),
                ),
                child: Theme(
                  data: Theme.of(
                    context,
                  ).copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    backgroundColor: palette.card,
                    collapsedBackgroundColor: palette.card,
                    tilePadding: const EdgeInsets.symmetric(horizontal: 16),
                    childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    title: Text(
                      'Inspection',
                      style: AppFonts.body(
                        fontSize: AppText.body,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    // Count + chevron, so it reads as tappable.
                    subtitle: Text(
                      '${jobCard.inspectionChecklist.values.where((v) => v).length} of '
                      '${jobCard.inspectionChecklist.length} checked · tap to view',
                      style: AppFonts.body(
                        fontSize: AppText.label,
                        color: palette.textSecondary,
                      ),
                    ),
                    children: [
                      for (final entry in jobCard.inspectionChecklist.entries)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            children: [
                              Icon(
                                entry.value
                                    ? Icons.check_rounded
                                    : Icons.remove_rounded,
                                size: 16,
                                color: entry.value
                                    ? palette.paid
                                    : palette.textMuted,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  entry.key,
                                  style: AppFonts.body(
                                    fontSize: AppText.caption,
                                    color: entry.value
                                        ? palette.textPrimary
                                        : palette.textMuted,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],

            // Supervisor Notes (captured data; hidden when empty)
            if (_hasText(jobCard.supervisorNotes)) ...[
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Notes',
                          style: AppFonts.body(
                            fontSize: AppText.subtitle,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          jobCard.supervisorNotes!,
                          style: AppFonts.body(
                            fontSize: AppText.body,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],

            const SizedBox(height: 16),
            // Work Items & Spare Parts Table
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: palette.card,
                borderRadius: BorderRadius.circular(AppDimens.radiusTile),
                border: Border.all(color: palette.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          'Parts & labour',
                          style: AppFonts.body(
                            fontSize: AppText.subtitle,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      // A billed job locks its items so they can no longer
                      // diverge from the invoice; the disabled button carries
                      // an explanatory tooltip.
                      Tooltip(
                        message: itemsLocked
                            ? 'Locked — already billed'
                            : 'Edit the work items on this job card',
                        child: TextButton.icon(
                          onPressed: itemsLocked || !_isJobActive(jobCard)
                              ? null
                              : () => _editWorkItems(jobCard),
                          icon: const Icon(Icons.edit_note_rounded, size: 18),
                          label: const Text('Edit items'),
                        ),
                      ),
                    ],
                  ),
                  if (jobCard.items.isEmpty) ...[
                    const SizedBox(height: 12),
                    Center(
                      child: Text(
                        'No parts or labour yet.',
                        style: AppFonts.body(
                          color: palette.textMuted,
                          fontSize: AppText.caption,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                    if (_isJobActive(jobCard) && !itemsLocked) ...[
                      const SizedBox(height: 10),
                      Center(
                        child: OutlinedButton.icon(
                          onPressed: () => _editWorkItems(jobCard),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 44),
                          ),
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: const Text('Add part or labour'),
                        ),
                      ),
                    ],
                    const SizedBox(height: 4),
                  ] else ...[
                    const Divider(),
                    if (_isJobActive(jobCard) && !itemsLocked)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          'Swipe an item left to remove it',
                          style: AppFonts.body(
                            fontSize: AppText.label,
                            color: palette.textMuted,
                          ),
                        ),
                      ),
                    ...jobCard.items.map((item) {
                      final row = Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.name,
                                    style: AppFonts.body(
                                      fontSize: AppText.body,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    [
                                      '${formatQuantity(item.quantity)} ${item.unit} x ${CurrencyFormatter.format(item.unitPrice)}',
                                      ?item.discountLabel,
                                    ].join(' • '),
                                    style: AppFonts.body(
                                      fontSize: AppText.label,
                                      color: palette.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              CurrencyFormatter.formatExact(item.taxableAmount),
                              style: AppFonts.figure(
                                fontSize: AppText.body,
                                fontWeight: FontWeight.w700,
                                color: palette.textPrimary,
                              ),
                            ),
                          ],
                        ),
                      );
                      if (!_isJobActive(jobCard) || itemsLocked) return row;
                      // Swipe-to-remove with Undo replaces the bin icon that
                      // sat right next to the price.
                      return Dismissible(
                        key: ValueKey('item-${item.id}'),
                        direction: DismissDirection.endToStart,
                        background: Container(
                          alignment: Alignment.centerRight,
                          padding: const EdgeInsets.only(right: 16),
                          decoration: BoxDecoration(
                            color: palette.absent.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            Icons.delete_outline_rounded,
                            color: palette.absent,
                          ),
                        ),
                        onDismissed: (_) => _removeItem(jobCard, item),
                        child: row,
                      );
                    }),
                    const Divider(),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            'Parts',
                            style: AppFonts.body(
                              fontSize: AppText.caption,
                              color: palette.textSecondary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          CurrencyFormatter.format(jobCard.partsSubtotal),
                          style: AppFonts.body(
                            fontSize: AppText.caption,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            'Labour',
                            style: AppFonts.body(
                              fontSize: AppText.caption,
                              color: palette.textSecondary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          CurrencyFormatter.format(jobCard.labourSubtotal),
                          style: AppFonts.body(
                            fontSize: AppText.caption,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    if (jobCard.taxTotal > 0) ...[
                      const SizedBox(height: 4),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              'GST',
                              style: AppFonts.body(
                                fontSize: AppText.caption,
                                color: palette.textSecondary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            CurrencyFormatter.format(jobCard.taxTotal),
                            style: AppFonts.body(
                              fontSize: AppText.caption,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            'Total',
                            style: AppFonts.body(
                              fontSize: AppText.subtitle,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          CurrencyFormatter.format(jobCard.grandTotal),
                          style: AppFonts.body(
                            fontSize: AppText.title,
                            fontWeight: FontWeight.w700,
                            color: palette.primary,
                          ),
                        ),
                      ],
                    ),
                    if (!provider.invoices.any(
                      (i) => i.jobCardId == jobCard.id,
                    ))
                      GstWarnings(
                        items: jobCard.items,
                        customer: provider.getCustomerById(jobCard.customerId),
                      ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildActionBar(
    JobCard jobCard,
    Invoice? existingInvoice,
    bool itemsLocked,
    AppPalette palette,
  ) {
    final next = _nextStep(jobCard.status);
    final active = _isJobActive(jobCard);
    final noItems = jobCard.items.isEmpty;

    // Primary: view the bill once it exists; otherwise add items while
    // there is nothing to bill, then create the bill.
    final (String, IconData, VoidCallback?) primary = existingInvoice != null
        ? (
            'View bill',
            Icons.receipt_rounded,
            () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) =>
                    InvoicePreviewScreen(invoiceId: existingInvoice.id),
              ),
            ),
          )
        : noItems && active && !itemsLocked
        ? ('Add items', Icons.add_rounded, () => _editWorkItems(jobCard))
        : (
            'Create bill',
            Icons.receipt_long_rounded,
            noItems ? null : () => _generateInvoice(jobCard),
          );

    return Container(
      decoration: BoxDecoration(
        color: palette.card,
        border: Border(top: BorderSide(color: palette.border)),
      ),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: 8),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
          child: Row(
            children: [
              if (next != null) ...[
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _changeStatus(jobCard, next.$2),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 50),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    child: Text(
                      next.$1,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: primary.$3,
                  icon: Icon(primary.$2, size: 18),
                  label: Text(
                    primary.$1,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(0, 50),
                    backgroundColor: palette.primary,
                    foregroundColor: palette.onPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInfoColumn(String label, String value) {
    final palette = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppFonts.body(
            fontSize: AppText.label,
            color: palette.textMuted,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: AppFonts.body(
            fontSize: AppText.body,
            fontWeight: FontWeight.w700,
            color: palette.textPrimary,
          ),
        ),
      ],
    );
  }
}
