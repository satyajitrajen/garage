import 'package:flutter/material.dart';

enum ItemCategory {
  sparePart,
  labour,
  fluids,
  tyresBattery,
  transportMisc,
  custom,
}

extension ItemCategoryExtension on ItemCategory {
  String get displayName {
    switch (this) {
      case ItemCategory.sparePart:
        return 'Spare Parts';
      case ItemCategory.labour:
        return 'Labour & Service';
      case ItemCategory.fluids:
        return 'Oils & Fluids';
      case ItemCategory.tyresBattery:
        return 'Tyres & Battery';
      case ItemCategory.transportMisc:
        return 'Transport / Misc';
      case ItemCategory.custom:
        return 'Custom Item';
    }
  }

  /// Distinct glyph per category so pickers and lists scan at a glance.
  IconData get icon {
    switch (this) {
      case ItemCategory.sparePart:
        return Icons.settings_rounded;
      case ItemCategory.labour:
        return Icons.build_rounded;
      case ItemCategory.fluids:
        return Icons.water_drop_rounded;
      case ItemCategory.tyresBattery:
        return Icons.battery_charging_full_rounded;
      case ItemCategory.transportMisc:
        return Icons.local_shipping_rounded;
      case ItemCategory.custom:
        return Icons.edit_note_rounded;
    }
  }
}

class MaintenanceItem {
  final String id;
  final String name;
  final ItemCategory category;
  final double unitPrice;
  final double quantity;
  final String unit; // 'Pcs', 'Ltr', 'Hours', 'Set', 'Bottle', 'Job'
  final double discountPercent;
  final double taxPercent; // e.g. 18.0 for 18% GST or 0
  final bool isLabour;
  final String? partNumber;

  /// HSN code of a part or SAC of a labour line.
  final String? hsnCode;
  final String? notes;
  final String? assignedStaffId;

  MaintenanceItem({
    required this.id,
    required this.name,
    required this.category,
    required this.unitPrice,
    this.quantity = 1.0,
    this.unit = 'Pcs',
    this.discountPercent = 0.0,
    this.taxPercent = 0.0,
    this.isLabour = false,
    this.partNumber,
    this.hsnCode,
    this.notes,
    this.assignedStaffId,
  });

  double get grossAmount => unitPrice * quantity;
  double get discountAmount => grossAmount * (discountPercent / 100);
  double get taxableAmount => grossAmount - discountAmount;
  double get taxAmount => taxableAmount * (taxPercent / 100);
  double get totalAmount => taxableAmount + taxAmount;

  /// "HSN 851240" or "SAC 998714", null without a code.
  String? get hsnLabel =>
      (hsnCode ?? '').isEmpty ? null : '${isLabour ? 'SAC' : 'HSN'} $hsnCode';

  /// "10% off" for a discounted line (rounded to one decimal), else null.
  /// Shown under the line so Rate × Qty vs Amount is explained.
  String? get discountLabel {
    if (discountPercent <= 0.05) return null;
    final rounded = (discountPercent * 10).round() / 10;
    final text = rounded == rounded.roundToDouble()
        ? rounded.toStringAsFixed(0)
        : rounded.toStringAsFixed(1);
    return '$text% off';
  }

  MaintenanceItem copyWith({
    String? id,
    String? name,
    ItemCategory? category,
    double? unitPrice,
    double? quantity,
    String? unit,
    double? discountPercent,
    double? taxPercent,
    bool? isLabour,
    String? partNumber,
    String? hsnCode,
    String? notes,
    String? assignedStaffId,
  }) {
    return MaintenanceItem(
      id: id ?? this.id,
      name: name ?? this.name,
      category: category ?? this.category,
      unitPrice: unitPrice ?? this.unitPrice,
      quantity: quantity ?? this.quantity,
      unit: unit ?? this.unit,
      discountPercent: discountPercent ?? this.discountPercent,
      taxPercent: taxPercent ?? this.taxPercent,
      isLabour: isLabour ?? this.isLabour,
      partNumber: partNumber ?? this.partNumber,
      hsnCode: hsnCode ?? this.hsnCode,
      notes: notes ?? this.notes,
      assignedStaffId: assignedStaffId ?? this.assignedStaffId,
    );
  }
}
