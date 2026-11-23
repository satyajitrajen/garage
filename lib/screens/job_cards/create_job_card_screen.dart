import 'package:flutter/material.dart';
import 'package:garage_manager/theme/app_fonts.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';
import '../../models/customer.dart';
import '../../models/vehicle.dart';
import '../../models/job_card.dart';
import '../../models/maintenance_item.dart';
import '../../models/staff.dart';
import '../../providers/garage_provider.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_palette.dart';
import '../../utils/app_snack_bar.dart';
import '../../utils/currency_formatter.dart';
import '../../utils/date_formatter.dart';
import '../../widgets/edit_item_dialog.dart';
import '../maintenance/add_maintenance_screen.dart';
import 'job_card_detail_screen.dart';
import '../../theme/app_text.dart';
import '../../utils/error_message.dart';
import '../../utils/grouped_number.dart';
import '../../utils/quantity_formatter.dart';
import '../../widgets/premium_widgets.dart';
import '../../widgets/form_surfaces.dart';
import '../../widgets/flow_stepper.dart';

class CreateJobCardScreen extends StatefulWidget {
  /// Customer/vehicle a NEW job card is created for. The screen shows them as
  /// a read-only summary banner; the caller decides them before pushing.
  final Customer? customer;
  final Vehicle? vehicle;

  /// Non-null puts the screen in edit mode: fields are prefilled from this
  /// job card and saving updates it (id, number, status and timestamps kept).
  final JobCard? existing;

  /// Edit mode only: when true the job card's items are locked (billed on an
  /// invoice) — the items section is read-only and saving keeps the original
  /// items instead of the editor's selection.
  final bool itemsLocked;

  /// Set when this screen is the last step of a multi-screen flow (e.g. new
  /// customer → job card): shows a stepper with this screen as the last step.
  final List<FlowStep>? flowSteps;

  const CreateJobCardScreen({
    super.key,
    this.customer,
    this.vehicle,
    this.existing,
    this.itemsLocked = false,
    this.flowSteps,
    // Debug-only guard: a NEW job card always needs a customer AND vehicle —
    // the read-only summary banner and the save path both rely on them.
  }) : assert(existing != null || (customer != null && vehicle != null));

  @override
  State<CreateJobCardScreen> createState() => _CreateJobCardScreenState();
}

class _CreateJobCardScreenState extends State<CreateJobCardScreen> {
  final _formKey = GlobalKey<FormState>();
  final _complaintController = TextEditingController();
  final _kmController = TextEditingController();
  final _notesController = TextEditingController();
  final _estCostController = TextEditingController();

  final List<String> _complaints = [];
  final List<MaintenanceItem> _selectedItems = [];
  String? _assignedStaffId;
  String _fuelLevel = '1/2';
  late DateTime _promisedDate;
  bool _isSaving = false;

  bool get _isEditing => widget.existing != null;

  /// Items are only ever locked on the edit path (a billed job card); the
  /// create path has no originals to preserve, so the flag alone is not enough.
  bool get _itemsLocked => _isEditing && widget.itemsLocked;

  // The model's checklist items, all unticked: the mechanic ticks what was
  // actually checked, so "8 of 8 checked" can't appear without an
  // inspection. Edit mode swaps this for a mutable copy of the job card's
  // own captured checklist.
  final Map<String, bool> _inspectionChecklist = JobCard.uncheckedChecklist;

  @override
  void initState() {
    super.initState();
    final provider = context.read<GarageProvider>();
    _promisedDate = provider.defaultPromisedDelivery();
    _kmController.text = widget.vehicle == null
        ? ''
        : groupDigits(widget.vehicle!.currentKm);

    // Edit mode: prefill everything from the job card being edited.
    final existing = widget.existing;
    if (existing != null) {
      _promisedDate = existing.promisedDeliveryDate;
      _kmController.text = groupDigits(existing.kmReading);
      _complaints.addAll(existing.customerComplaints);
      _selectedItems.addAll(existing.items.map((item) => item.copyWith()));
      _notesController.text = existing.supervisorNotes ?? '';
      _estCostController.text = existing.estimatedCostNote ?? '';
      _inspectionChecklist
        ..clear()
        ..addAll(Map<String, bool>.from(existing.inspectionChecklist));
      // Dropdowns assert when their initial value is not among the options,
      // so a staff member that no longer exists / is inactive falls back to
      // unassigned instead of crashing the form.
      _assignedStaffId =
          provider.staff.any(
            (s) => s.id == existing.assignedStaffId && s.isActive,
          )
          ? existing.assignedStaffId
          : null;
      _fuelLevel =
          const [
            'Empty',
            '1/4',
            '1/2',
            '3/4',
            'Full',
          ].contains(existing.fuelLevel)
          ? existing.fuelLevel
          : '1/2';
    }
  }

  @override
  void dispose() {
    _complaintController.dispose();
    _kmController.dispose();
    _notesController.dispose();
    _estCostController.dispose();
    super.dispose();
  }

  void _addComplaint() {
    final text = _complaintController.text.trim();
    if (text.isNotEmpty) {
      setState(() {
        _complaints.add(text);
        _complaintController.clear();
      });
    }
  }

  void _openAddItems() async {
    final items = await Navigator.push<List<MaintenanceItem>>(
      context,
      MaterialPageRoute(
        builder: (_) => AddMaintenanceScreen(
          initialItems: _selectedItems,
          title: 'Add items',
        ),
      ),
    );

    if (!mounted) return;
    if (items != null) {
      setState(() {
        _selectedItems.clear();
        _selectedItems.addAll(items);
      });
    }
  }

  Future<void> _editSelectedItem(int index) async {
    final updated = await showEditItemDialog(context, _selectedItems[index]);
    if (updated == null || !mounted) return;
    setState(() => _selectedItems[index] = updated);
  }

  void _pickPromisedDate() async {
    // One wheel sheet for date + time (was a calendar popup then a clock
    // popup).
    final now = DateTime.now();
    final picked = await showDateTimeSheet(
      context,
      title: 'Promised delivery',
      initial: _promisedDate,
      minimum: now.subtract(const Duration(minutes: 1)),
      maximum: now.add(const Duration(days: 60)),
    );
    if (picked != null && mounted) {
      setState(() => _promisedDate = picked);
    }
  }

  Future<void> _saveJobCard() async {
    // Latch: a fast double-tap on Save must not create two job cards.
    if (_isSaving) return;
    if (_complaints.isEmpty && _complaintController.text.trim().isEmpty) {
      showAppSnackBar(
        context,
        'Please add at least one customer complaint or service requirement',
        type: SnackBarType.info,
      );
      return;
    }

    setState(() => _isSaving = true);

    if (_complaintController.text.trim().isNotEmpty) {
      _complaints.add(_complaintController.text.trim());
      _complaintController.clear();
    }

    final provider = Provider.of<GarageProvider>(context, listen: false);
    // Edit path: resolve the freshest record at save time — widget.existing
    // was captured at construction and the job card's identity/status fields
    // (id, number, status, timestamps) may have moved on since. Items follow
    // the same fresh record so the T16 lock semantics operate on one object.
    final JobCard? existing = widget.existing == null
        ? null
        : (provider.getJobCardById(widget.existing!.id) ?? widget.existing);
    // Rebuilt explicitly (not copyWith) so fields the form does not edit —
    // id, jobCardNumber, status, createdAt, completedAt — carry over from the
    // fresh record on the edit path, the same approach the quotation edit uses.
    final jobCard = JobCard(
      id: existing?.id ?? const Uuid().v4(),
      // Numbers are generated only for new job cards.
      jobCardNumber: existing?.jobCardNumber ?? '',
      customerId: existing?.customerId ?? widget.customer!.id,
      vehicleId: existing?.vehicleId ?? widget.vehicle!.id,
      customerComplaints: _complaints,
      inspectionChecklist: _inspectionChecklist,
      fuelLevel: _fuelLevel,
      kmReading:
          parseGroupedInt(_kmController.text) ??
          existing?.kmReading ??
          widget.vehicle?.currentKm ??
          0,
      assignedStaffId: _assignedStaffId,
      status: existing?.status ?? JobStatus.inProgress,
      promisedDeliveryDate: _promisedDate,
      createdAt: existing?.createdAt,
      completedAt: existing?.completedAt,
      // When the items are locked (billed on an invoice) the originals are
      // carried over untouched so they keep matching the printed invoice —
      // the editor's _selectedItems are display-only in that state.
      items: _itemsLocked ? existing!.items : _selectedItems,
      estimatedCostNote: _estCostController.text.trim().isEmpty
          ? null
          : _estCostController.text.trim(),
      supervisorNotes: _notesController.text.trim().isEmpty
          ? null
          : _notesController.text.trim(),
    );

    try {
      if (_isEditing) {
        await provider.updateJobCard(jobCard);
        if (!mounted) return;

        showAppSnackBar(
          context,
          'Job Card ${jobCard.jobCardNumber} updated successfully!',
          type: SnackBarType.success,
        );

        Navigator.pop(context);
      } else {
        final created = await provider.addJobCard(jobCard);
        if (!mounted) return;

        showAppSnackBar(
          context,
          'Job Card ${created.jobCardNumber} created successfully!',
          type: SnackBarType.success,
        );

        // Drop the customer/vehicle pickers and this form so Back from the
        // new job card returns to the main tabs, not into the creation flow.
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(
            builder: (_) => JobCardDetailScreen(jobCardId: created.id),
          ),
          (route) => route.isFirst,
        );
      }
    } catch (e) {
      if (!mounted) return;
      showAppSnackBar(context, errorMessage(e), type: SnackBarType.error);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  /// The form is split into steps so nothing needs a long scroll:
  /// check-in details, then complaints + inspection, then work + notes.
  static const _steps = [
    FlowStep('Check-in', Icons.speed_rounded),
    FlowStep('Complaints', Icons.report_problem_outlined),
    FlowStep('Work', Icons.build_rounded),
  ];
  static const _stepTitles = [
    'Vehicle check-in',
    'What does the customer need?',
    'Work, parts & notes',
  ];
  int _step = 0;

  bool get _onLastStep => _step == _steps.length - 1;

  void _goTo(int step) {
    FocusScope.of(context).unfocus();
    setState(() => _step = step.clamp(0, _steps.length - 1));
  }

  void _next() {
    // Complaints are required: check before leaving that step instead of
    // only at the end.
    if (_step == 1 &&
        _complaints.isEmpty &&
        _complaintController.text.trim().isEmpty) {
      showAppSnackBar(
        context,
        'Add at least one complaint or service requirement',
        type: SnackBarType.info,
      );
      return;
    }
    if (_step == 1 && _complaintController.text.trim().isNotEmpty) {
      _addComplaint();
    }
    _goTo(_step + 1);
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<GarageProvider>(context);
    final palette = context.palette;

    // Edit mode: the customer/vehicle are locked, so they are resolved from
    // the provider by the job card's ids and shown read-only below.
    final Customer? customer = _isEditing
        ? provider.getCustomerById(widget.existing!.customerId)
        : widget.customer;
    final Vehicle? vehicle = _isEditing
        ? provider.getVehicleById(widget.existing!.vehicleId)
        : widget.vehicle;

    // Inside the new customer → job flow the form's own steps continue that
    // flow's stepper; otherwise they stand alone.
    final outer = widget.flowSteps;
    final allSteps = outer == null
        ? _steps
        : [...outer.sublist(0, outer.length - 1), ..._steps];
    final current = (outer == null ? 0 : outer.length - 1) + _step;

    final stepChildren = switch (_step) {
      0 => _checkInStep(provider, palette, customer, vehicle),
      1 => _complaintsStep(palette),
      _ => _workStep(palette),
    };

    return PopScope(
      // Back on a later step goes to the previous step, not out of the form.
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _goTo(_step - 1);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            _isEditing ? 'Edit job' : 'New job',
            style: AppFonts.body(fontWeight: FontWeight.w700),
          ),
          actions: [
            // Editing: save from any step, no need to walk to the end.
            if (_isEditing && !_onLastStep)
              TextButton(
                onPressed: _isSaving ? null : _saveJobCard,
                child: const Text('Save'),
              ),
          ],
          bottom: flowStepperBar(steps: allSteps, current: current),
        ),
        body: Form(
          key: _formKey,
          child: SingleChildScrollView(
            // New key per step so each step opens scrolled to the top.
            key: ValueKey('job-step-$_step'),
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Counts the whole flow (e.g. "Step 2 of 4" after adding
                // the customer), matching the stepper above.
                Text(
                  'Step ${current + 1} of ${allSteps.length}',
                  style: AppFonts.body(
                    fontSize: AppText.label,
                    fontWeight: FontWeight.w700,
                    color: palette.primary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _stepTitles[_step],
                  style: AppFonts.display(
                    fontSize: AppText.headline,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 16),
                ...stepChildren,
              ],
            ),
          ),
        ),
        bottomNavigationBar: _stepActions(palette),
      ),
    );
  }

  Widget _stepActions(AppPalette palette) {
    final primaryLabel = _onLastStep
        ? (_isEditing ? 'Save changes' : 'Create job card')
        : 'Next';
    return Container(
      decoration: BoxDecoration(
        color: palette.card,
        border: Border(top: BorderSide(color: palette.border)),
      ),
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: 8),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
          child: Row(
            children: [
              if (_step > 0) ...[
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _isSaving ? null : () => _goTo(_step - 1),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 50),
                    ),
                    icon: const Icon(Icons.arrow_back_rounded, size: 18),
                    label: const Text('Back'),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                flex: _step > 0 ? 2 : 1,
                child: FilledButton.icon(
                  onPressed: _isSaving
                      ? null
                      : (_onLastStep ? _saveJobCard : _next),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 50),
                    backgroundColor: palette.primary,
                    foregroundColor: palette.onPrimary,
                  ),
                  icon: _isSaving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Icon(
                          _onLastStep
                              ? Icons.check_circle_rounded
                              : Icons.arrow_forward_rounded,
                          size: 18,
                        ),
                  label: Text(primaryLabel),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _checkInStep(
    GarageProvider provider,
    AppPalette palette,
    Customer? customer,
    Vehicle? vehicle,
  ) => [
    // Customer & Vehicle summary banner (read-only; locked in edit mode)
    Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(AppDimens.radiusTile),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: palette.primary.withOpacity(0.12),
              borderRadius: BorderRadius.circular(AppDimens.radiusBadge),
            ),
            child: Icon(
              Icons.car_repair_rounded,
              color: palette.primary,
              size: 26,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  vehicle?.registrationNumber ?? 'Vehicle',
                  style: AppFonts.body(
                    fontSize: AppText.title,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${vehicle?.displayName ?? '—'} • ${customer?.name ?? '—'}',
                  style: AppFonts.body(
                    fontSize: AppText.body,
                    color: palette.textSecondary,
                  ),
                ),
                if (_isEditing) ...[
                  const SizedBox(height: 2),
                  Text(
                    '${widget.existing!.jobCardNumber} • customer & vehicle locked',
                    style: AppFonts.body(
                      fontSize: AppText.label,
                      color: palette.textMuted,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (_isEditing)
            Icon(Icons.lock_rounded, size: 18, color: palette.textMuted),
        ],
      ),
    ),
    const SizedBox(height: 20),

    // Current KM & Fuel Level Row
    Row(
      children: [
        Expanded(
          child: TextFormField(
            controller: _kmController,
            inputFormatters: const [GroupedDigitsInputFormatter()],
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: 'Current KM *',
              prefixIcon: Icon(Icons.speed_rounded, color: palette.primary),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: _fuelLevel,
            decoration: InputDecoration(
              labelText: 'Fuel Gauge',
              prefixIcon: Icon(
                Icons.local_gas_station_rounded,
                color: palette.primary,
              ),
            ),
            items: const [
              DropdownMenuItem(value: 'Empty', child: Text('Empty / Reserve')),
              DropdownMenuItem(value: '1/4', child: Text('1/4 Tank')),
              DropdownMenuItem(value: '1/2', child: Text('1/2 Tank')),
              DropdownMenuItem(value: '3/4', child: Text('3/4 Tank')),
              DropdownMenuItem(value: 'Full', child: Text('Full Tank')),
            ],
            onChanged: (val) => setState(() => _fuelLevel = val ?? '1/2'),
          ),
        ),
      ],
    ),
    const SizedBox(height: 20),

    // Lead Mechanic & Delivery Date
    Row(
      children: [
        Expanded(
          child: DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: _assignedStaffId,
            decoration: InputDecoration(
              labelText: 'Assign Mechanic',
              prefixIcon: Icon(
                Icons.person_pin_rounded,
                color: palette.primary,
              ),
            ),
            hint: const Text('Select Mechanic'),
            items: provider.staff
                .where((s) => s.isActive)
                .map(
                  (s) => DropdownMenuItem(
                    value: s.id,
                    child: Text(
                      '${s.name} (${s.role.displayName})',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                )
                .toList(),
            onChanged: (val) => setState(() => _assignedStaffId = val),
          ),
        ),
      ],
    ),
    const SizedBox(height: 14),

    // Promised Delivery Date & Time
    InkWell(
      onTap: _pickPromisedDate,
      borderRadius: BorderRadius.circular(AppDimens.radiusBadge),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: palette.card,
          borderRadius: BorderRadius.circular(AppDimens.radiusBadge),
          border: Border.all(color: palette.border),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Icon(Icons.access_time_rounded, color: palette.primary, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Promised Delivery Time',
                    style: AppFonts.body(
                      fontSize: AppText.label,
                      color: palette.textMuted,
                    ),
                  ),
                  Text(
                    AppDateFormatter.formatDateTime(_promisedDate),
                    style: AppFonts.body(
                      fontSize: AppText.subtitle,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.edit_calendar_rounded, size: 18, color: palette.primary),
          ],
        ),
      ),
    ),
  ];

  List<Widget> _complaintsStep(AppPalette palette) => [
    // Customer Complaints / Demands
    Text(
      'Customer Complaints & Voice',
      style: AppFonts.body(
        fontSize: AppText.title,
        fontWeight: FontWeight.w700,
      ),
    ),
    const SizedBox(height: 8),
    Row(
      children: [
        Expanded(
          child: TextField(
            controller: _complaintController,
            decoration: const InputDecoration(
              hintText: 'e.g. Brake noise, Oil leak, AC cooling slow...',
            ),
            onSubmitted: (_) => _addComplaint(),
          ),
        ),
        const SizedBox(width: 8),
        IconButton.filled(
          onPressed: _addComplaint,
          icon: const Icon(Icons.add_rounded),
          style: IconButton.styleFrom(
            backgroundColor: palette.primary,
            foregroundColor: palette.onPrimary,
          ),
        ),
      ],
    ),
    if (_complaints.isNotEmpty) ...[
      const SizedBox(height: 10),
      ..._complaints.asMap().entries.map((entry) {
        return Container(
          margin: const EdgeInsets.only(bottom: 6),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: palette.primary.withOpacity(0.08),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              Icon(Icons.arrow_right_rounded, color: palette.primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  entry.value,
                  style: AppFonts.body(
                    fontSize: AppText.body,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Remove complaint',
                visualDensity: VisualDensity.compact,
                onPressed: () =>
                    setState(() => _complaints.removeAt(entry.key)),
                icon: Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: palette.textMuted,
                ),
              ),
            ],
          ),
        );
      }),
    ],
    const SizedBox(height: 24),

    // Inspection Checklist
    Row(
      children: [
        Expanded(
          child: Text(
            'Inspection & Vehicle Health Checklist',
            style: AppFonts.body(
              fontSize: AppText.title,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        // One tap ticks everything (or clears it again once all
        // are ticked) for a routine all-OK inspection.
        Builder(
          builder: (context) {
            final allChecked = _inspectionChecklist.values.every((v) => v);
            return TextButton(
              onPressed: () => setState(() {
                for (final key in _inspectionChecklist.keys) {
                  _inspectionChecklist[key] = !allChecked;
                }
              }),
              child: Text(allChecked ? 'Clear all' : 'Check all'),
            );
          },
        ),
      ],
    ),
    const SizedBox(height: 8),
    Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(AppDimens.radiusTile),
        border: Border.all(color: palette.border),
      ),
      // Own Material so the tiles' ink isn't hidden by the
      // container's background.
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          children: _inspectionChecklist.keys.map((key) {
            final checked = _inspectionChecklist[key] ?? true;
            return CheckboxListTile(
              value: checked,
              title: Text(key, style: AppFonts.body(fontSize: AppText.body)),
              activeColor: palette.paid,
              dense: true,
              contentPadding: EdgeInsets.zero,
              onChanged: (val) {
                setState(() {
                  _inspectionChecklist[key] = val ?? false;
                });
              },
            );
          }).toList(),
        ),
      ),
    ),
  ];

  List<Widget> _workStep(AppPalette palette) => [
    // Items / Parts Selector Button
    Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            'Parts & labour (${_selectedItems.length})',
            style: AppFonts.body(
              fontSize: AppText.title,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        // A billed job locks its items; the disabled button carries
        // the same explanatory tooltip as the detail screen.
        Tooltip(
          message: _itemsLocked
              ? 'Locked — already billed'
              : 'Add parts & labour items',
          child: TextButton.icon(
            onPressed: _itemsLocked ? null : _openAddItems,
            icon: const Icon(Icons.add_circle_outline_rounded, size: 18),
            label: const Text('Add items'),
          ),
        ),
      ],
    ),
    if (_selectedItems.isEmpty)
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
          'No parts or labour yet — you can add them later too.',
          style: AppFonts.body(
            fontSize: AppText.label,
            color: palette.textMuted,
          ),
        ),
      )
    else ...[
      const SizedBox(height: 8),
      // One card: a row per line (name, qty × rate, amount) and the total.
      PremiumCard(
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            for (final entry in _selectedItems.asMap().entries) ...[
              if (entry.key > 0) Divider(height: 1, color: palette.divider),
              InkWell(
                onTap: _itemsLocked ? null : () => _editSelectedItem(entry.key),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              entry.value.name,
                              style: AppFonts.body(
                                fontSize: AppText.body,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${formatQuantity(entry.value.quantity)} × ${CurrencyFormatter.formatExact(entry.value.unitPrice)}'
                              '${_itemsLocked ? '' : '  ·  tap to edit'}',
                              style: AppFonts.body(
                                fontSize: AppText.label,
                                color: palette.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        CurrencyFormatter.formatExact(entry.value.totalAmount),
                        style: AppFonts.figure(fontSize: AppText.subtitle),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: palette.cardAlt,
                border: Border(top: BorderSide(color: palette.border)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Total',
                      style: AppFonts.body(
                        fontSize: AppText.body,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    CurrencyFormatter.formatExact(
                      _selectedItems.fold<double>(
                        0,
                        (sum, i) => sum + i.totalAmount,
                      ),
                    ),
                    style: AppFonts.figure(
                      fontSize: AppText.title,
                      color: palette.primary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ],
    const SizedBox(height: 16),

    // Internal Notes
    TextFormField(
      controller: _notesController,
      maxLines: 2,
      decoration: const InputDecoration(
        labelText: 'Supervisor Diagnostic Remarks',
        hintText:
            'e.g. Scratches on front left bumper noted, spare wheel in trunk',
      ),
    ),
    const SizedBox(height: 14),

    // Estimated Cost Note
    TextFormField(
      controller: _estCostController,
      decoration: InputDecoration(
        labelText: 'Est. cost note (optional)',
        hintText: 'e.g. Approx 4,000 depending on parts availability',
        prefixIcon: Icon(Icons.description_rounded, color: palette.primary),
      ),
    ),
  ];
}
