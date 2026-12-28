import 'package:flutter/material.dart';

import '../models/maintenance_item.dart';
import 'form_surfaces.dart';
import 'gst_widgets.dart';

/// Lets the user change the price, quantity, discount and HSN/SAC code of a line that is
/// already selected (e.g. a catalog part whose price differs for this job).
/// Returns the updated item, or null when cancelled.
Future<MaintenanceItem?> showEditItemDialog(
  BuildContext context,
  MaintenanceItem item,
) {
  String fmt(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();
  final priceController = TextEditingController(text: fmt(item.unitPrice));
  final qtyController = TextEditingController(text: fmt(item.quantity));
  // An estimate's rupee discount makes long percents like 3.7037037037. Shown
  // short, and kept exact unless the user types another one.
  final shownDiscount = fmt(double.parse(item.discountPercent.toStringAsFixed(2)));
  final discountController = TextEditingController(text: shownDiscount);
  final hsnController = TextEditingController(text: item.hsnCode);
  final formKey = GlobalKey<FormState>();

  String? positive(String? v) {
    final n = double.tryParse(v?.trim() ?? '');
    if (n == null || n <= 0) return 'Must be greater than zero';
    return null;
  }

  void submit(BuildContext ctx) {
    if (!formKey.currentState!.validate()) return;
    Navigator.pop(
      ctx,
      item.copyWith(
        unitPrice: double.parse(priceController.text.trim()),
        quantity: double.parse(qtyController.text.trim()),
        discountPercent: discountController.text.trim() == shownDiscount
            ? item.discountPercent
            : double.parse(discountController.text.trim()),
        hsnCode: hsnController.text.trim(),
      ),
    );
  }

  const number = TextInputType.numberWithOptions(decimal: true);
  // Bottom sheet (was a popup): price first, then quantity and discount
  // side by side, and a full-width Update.
  return showFormSheet<MaintenanceItem>(
    context,
    title: item.name,
    subtitle:
        'Change the price, quantity, discount or HSN/SAC code for this job only.',
    builder: (ctx, _) => Form(
      key: formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            controller: priceController,
            autofocus: true,
            keyboardType: number,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Unit price',
              prefixText: '₹ ',
            ),
            validator: positive,
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextFormField(
                  controller: qtyController,
                  keyboardType: number,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: 'Quantity',
                    suffixText: item.unit,
                  ),
                  validator: positive,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: discountController,
                  keyboardType: number,
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => submit(ctx),
                  decoration: const InputDecoration(
                    labelText: 'Discount',
                    suffixText: '%',
                  ),
                  validator: (v) {
                    final n = double.tryParse(v?.trim() ?? '');
                    if (n == null || n < 0 || n > 100) {
                      return 'Between 0 and 100';
                    }
                    return null;
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          HsnField(controller: hsnController, isLabour: item.isLabour),
          const SizedBox(height: 16),
          FormPrimaryButton(label: 'Update item', onPressed: () => submit(ctx)),
        ],
      ),
    ),
  );
}
