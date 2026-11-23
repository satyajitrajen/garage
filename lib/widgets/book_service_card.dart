import '../providers/garage_provider.dart';
import 'package:provider/provider.dart';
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
  bool _canStart(_ServiceType type) {
    if (type == _ServiceType.quickBill) return true;
    return _customer != null && _vehicle != null;
  }

  /// Picks a customer, then moves straight on to the vehicle: a customer
  /// with one vehicle gets it auto-selected, otherwise the vehicle picker
  /// opens next (so tapping "Vehicle" first doesn't look like it opened the
  /// wrong screen).
  Future<void> _selectCustomer() async {
    final picked = await Navigator.push<Customer>(
      context,
      MaterialPageRoute(
        builder: (_) => const CustomersListScreen(
          isSelectionMode: true,
          returnCustomer: true,
        ),
      ),
    );
    if (picked == null || !mounted) return;
    final vehicles = context.read<GarageProvider>().getVehiclesForCustomer(
      picked.id,
    );
    setState(() {
      _customer = picked;
      _vehicle = vehicles.length == 1 ? vehicles.first : null;
    });
    if (vehicles.length > 1) await _pickVehicle(picked);
  }

  Future<void> _selectVehicle() async {
    final customer = _customer;
    if (customer == null) {
      showAppSnackBar(
        context,
        'Choose the customer first, then their vehicle',
        type: SnackBarType.info,
      );
      await _selectCustomer();
      return;
    }
    await _pickVehicle(customer);
  }

  Future<void> _pickVehicle(Customer customer) async {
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

  void _start(_ServiceType type) {
    if (!_canStart(type)) {
      showAppSnackBar(
        context,
        'Select a customer and vehicle first',
        type: SnackBarType.info,
      );
      return;
    }
    final customer = _customer;
    final vehicle = _vehicle;
    if (type == _ServiceType.quickBill) {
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

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final customer = _customer;
    final vehicle = _vehicle;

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
                          'Pick the customer and vehicle, or start a quick bill straight away.',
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
                value:
                    vehicle?.registrationNumber ??
                    (customer == null
                        ? 'Choose a customer first'
                        : 'Select vehicle'),
                placeholder: vehicle == null,
                onTap: _selectVehicle,
                palette: palette,
              ),
              const SizedBox(height: 14),
              // Two direct actions instead of a mode toggle + Start button.
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () => _start(_ServiceType.quickBill),
                      icon: const Icon(Icons.receipt_long_rounded, size: 18),
                      label: const Text('Quick bill'),
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size(0, 50),
                        backgroundColor: palette.primary,
                        foregroundColor: palette.onPrimary,
                        elevation: 0,
                        textStyle: AppFonts.body(
                          fontSize: AppText.body,
                          fontWeight: FontWeight.w800,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _start(_ServiceType.newJob),
                      icon: const Icon(Icons.assignment_outlined, size: 18),
                      label: const Text('New job'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 50),
                        foregroundColor: palette.primary,
                        side: BorderSide(color: palette.primary, width: 1.4),
                        textStyle: AppFonts.body(
                          fontSize: AppText.body,
                          fontWeight: FontWeight.w800,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
