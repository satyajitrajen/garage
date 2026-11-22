import 'package:flutter/material.dart';
import 'package:garage_manager/theme/app_fonts.dart';

import '../models/customer.dart';
import '../models/vehicle.dart';
import '../screens/customers/customers_list_screen.dart';
import '../screens/job_cards/create_job_card_screen.dart';
import '../screens/vehicles/vehicle_selection_screen.dart';
import '../screens/workflow/quick_service_wizard.dart';
import '../theme/app_dimens.dart';
import '../theme/app_palette.dart';
import '../theme/app_text.dart';
import '../utils/app_snack_bar.dart';
import '../utils/permissions.dart';
import 'permission_gate.dart';

/// Hero card on the dashboard: pick customer → vehicle → start a quick bill
/// or a new job. Matches the premium Home mock.
class BookServiceCard extends StatefulWidget {
  const BookServiceCard({super.key});

  @override
  State<BookServiceCard> createState() => _BookServiceCardState();
}

enum _ServiceType { quickBill, newJob }

class _BookServiceCardState extends State<BookServiceCard> {
  Customer? _customer;
  Vehicle? _vehicle;
  _ServiceType _type = _ServiceType.quickBill;

  bool get _canStart {
    if (_type == _ServiceType.quickBill) return true;
    return _customer != null && _vehicle != null;
  }

  Future<void> _selectCustomer() async {
    final picked = await Navigator.push<Customer>(
      context,
      MaterialPageRoute(
        builder: (_) => const CustomersListScreen(isSelectionMode: true),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _customer = picked;
      _vehicle = null;
    });
  }

  Future<void> _selectVehicle() async {
    final customer = _customer;
    if (customer == null) {
      _selectCustomer();
      return;
    }
    final picked = await Navigator.push<Vehicle>(
      context,
      MaterialPageRoute(
        builder: (_) => VehicleSelectionScreen(
          customer: customer,
          targetAction: VehicleTargetAction.viewOnly,
        ),
      ),
    );
    if (picked != null && mounted) {
      setState(() => _vehicle = picked);
    }
  }

  void _start() {
    if (!_canStart) {
      showAppSnackBar(
        context,
        'Select a customer and vehicle first',
        type: SnackBarType.info,
      );
      return;
    }
    final customer = _customer;
    final vehicle = _vehicle;
    if (_type == _ServiceType.quickBill) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => QuickServiceWizard(
            initialCustomer: customer,
            initialVehicle: vehicle,
          ),
        ),
      );
    } else {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) =>
              CreateJobCardScreen(customer: customer!, vehicle: vehicle!),
        ),
      );
    }
  }

  Widget _pickerRow({
    required IconData icon,
    required String label,
    required String value,
    required bool placeholder,
    required VoidCallback onTap,
    required AppPalette palette,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppDimens.radiusInput),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: palette.cardAlt,
          borderRadius: BorderRadius.circular(AppDimens.radiusInput),
        ),
        child: Row(
          children: [
            Icon(icon, size: 20, color: palette.textMuted),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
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
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppFonts.body(
                      fontSize: AppText.body,
                      fontWeight: FontWeight.w600,
                      color: placeholder
                          ? palette.textMuted
                          : palette.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              color: palette.textMuted,
              size: 22,
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip(
    _ServiceType type,
    String label,
    IconData icon,
    AppPalette palette,
  ) {
    final selected = _type == type;
    // A mode choice, not an action: tinted + outlined when selected so only
    // the CTA below reads as the solid red button.
    return Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        onTap: () => setState(() => _type = type),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          height: 44,
          decoration: BoxDecoration(
            color: selected
                ? palette.primary.withValues(alpha: 0.08)
                : palette.cardAlt,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? palette.primary : Colors.transparent,
              width: 1.5,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                selected ? Icons.radio_button_checked : icon,
                size: 18,
                color: selected ? palette.primary : palette.textSecondary,
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: AppFonts.body(
                  fontSize: AppText.body,
                  fontWeight: FontWeight.w700,
                  color: selected ? palette.primary : palette.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final customer = _customer;
    final vehicle = _vehicle;
    final ctaLabel = _type == _ServiceType.quickBill
        ? 'Start bill'
        : 'Create job';

    return PermissionGate(
      permission: Permissions.jobcardsManage,
      child: Container(
        decoration: BoxDecoration(
          color: palette.card,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: palette.border),
          boxShadow: AppDimens.cardShadow(palette.textPrimary),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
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
                      Icons.build_circle_rounded,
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
                          'Start work',
                          style: AppFonts.body(
                            fontSize: AppText.title,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Pick a customer and vehicle, then bill or open a job.',
                          style: AppFonts.body(
                            fontSize: AppText.label,
                            color: palette.textSecondary,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _pickerRow(
                icon: Icons.person_outline_rounded,
                label: 'Customer',
                value: customer?.name ?? 'Select customer',
                placeholder: customer == null,
                onTap: _selectCustomer,
                palette: palette,
              ),
              const SizedBox(height: 10),
              _pickerRow(
                icon: Icons.directions_car_outlined,
                label: 'Vehicle',
                value: vehicle?.registrationNumber ?? 'Select vehicle',
                placeholder: vehicle == null,
                onTap: _selectVehicle,
                palette: palette,
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _chip(
                      _ServiceType.quickBill,
                      'Quick bill',
                      Icons.receipt_long_outlined,
                      palette,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _chip(
                      _ServiceType.newJob,
                      'New job',
                      Icons.event_note_outlined,
                      palette,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: _start,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: palette.primary,
                    foregroundColor: palette.onPrimary,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.22),
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: const Icon(
                          Icons.play_arrow_rounded,
                          size: 16,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        ctaLabel,
                        style: AppFonts.body(
                          fontSize: AppText.body,
                          fontWeight: FontWeight.w800,
                          color: palette.onPrimary,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
