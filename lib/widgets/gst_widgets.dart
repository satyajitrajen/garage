import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/customer.dart';
import '../models/maintenance_item.dart';
import '../providers/garage_provider.dart';
import '../theme/app_fonts.dart';
import '../theme/app_palette.dart';
import '../theme/app_text.dart';
import '../utils/gst_rules.dart';

/// HSN code of a part, or SAC of a labour line. Optional.
class HsnField extends StatelessWidget {
  const HsnField({
    super.key,
    required this.controller,
    required this.isLabour,
    this.fieldKey,
  });

  final TextEditingController controller;
  final bool isLabour;
  final GlobalKey<FormFieldState<String>>? fieldKey;

  @override
  Widget build(BuildContext context) => TextFormField(
    key: fieldKey,
    controller: controller,
    keyboardType: TextInputType.number,
    maxLength: maxHsnLength,
    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
    autovalidateMode: AutovalidateMode.onUnfocus,
    validator: validateHsn,
    decoration: InputDecoration(
      labelText: isLabour ? 'SAC code (optional)' : 'HSN code (optional)',
      hintText: isLabour ? 'e.g. $defaultLabourSac' : 'e.g. 870830',
      helperText: '4, 6 or 8 digits, printed on the bill',
      counterText: '',
    ),
  );
}

/// What to put right before billing [items]; nothing when all is well.
class GstWarnings extends StatelessWidget {
  const GstWarnings({super.key, required this.items, this.customer});

  final List<MaintenanceItem> items;
  final Customer? customer;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final warnings = gstWarnings(
      context.watch<GarageProvider>().profile,
      items,
      customer,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final warning in warnings)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 16,
                  color: palette.pending,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    warning,
                    style: AppFonts.body(
                      fontSize: AppText.label,
                      color: palette.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
