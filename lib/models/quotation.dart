import '../utils/gst_rules.dart';
import 'maintenance_item.dart';

enum QuotationStatus { draft, sent, approved, converted, rejected }

extension QuotationStatusExtension on QuotationStatus {
  String get displayName {
    switch (this) {
      case QuotationStatus.draft:
        return 'Draft';
      case QuotationStatus.sent:
        return 'Sent to Customer';
      case QuotationStatus.approved:
        return 'Customer Approved';
      case QuotationStatus.converted:
        return 'Converted to Job';
      case QuotationStatus.rejected:
        return 'Declined';
    }
  }
}

class Quotation {
  final String id;
  final String quotationNumber; // e.g. EST-1001
  final String customerId;
  final String vehicleId;
  final int kmReading;
  final List<MaintenanceItem> items;
  final double overallDiscount;

  /// Document-level GST rate. Only used by legacy estimates
  /// ([perItemTax] false); newer estimates tax each line at its own rate.
  final double taxPercent;
  final bool perItemTax;

  /// Which tax math applies, see [currentGstRules]. 0 on older documents,
  /// whose totals must not change.
  final int gstRules;

  /// Supplied to another state: IGST instead of CGST + SGST. Decided by the
  /// server, like [placeOfSupply] (a GST state code, or blank).
  final bool interState;
  final String placeOfSupply;
  final int validityDays;
  final QuotationStatus status;
  final String? notes;
  final DateTime createdAt;
  final DateTime validUntil;

  Quotation({
    required this.id,
    required this.quotationNumber,
    required this.customerId,
    required this.vehicleId,
    required this.kmReading,
    required this.items,
    this.overallDiscount = 0.0,
    this.taxPercent = 18.0,
    this.perItemTax = false,
    this.gstRules = 0,
    this.interState = false,
    this.placeOfSupply = '',
    this.validityDays = 7,
    this.status = QuotationStatus.draft,
    this.notes,
    DateTime? createdAt,
    DateTime? validUntil,
  }) : createdAt = createdAt ?? DateTime.now(),
       validUntil =
           validUntil ??
           (createdAt ?? DateTime.now()).add(Duration(days: validityDays));

  late final GstTotals _totals = GstTotals(
    items: items,
    discount: overallDiscount,
    taxPercent: taxPercent,
    perItemTax: perItemTax,
    gstRules: gstRules,
    interState: interState,
    placeOfSupply: placeOfSupply,
  );

  double get partsSubtotal => _totals.parts;
  double get labourSubtotal => _totals.labour;
  double get grossSubtotal => partsSubtotal + labourSubtotal;
  double get discountedAmount => _totals.taxable;

  /// Same meaning as on an invoice.
  Map<double, double> get taxBreakdown => _totals.tax;
  List<TaxLine> get taxLines => _totals.lines;
  double get totalTaxAmount => _totals.totalTax;
  double get grandTotal => _totals.grand;

  Quotation copyWith({
    String? id,
    String? quotationNumber,
    String? customerId,
    String? vehicleId,
    int? kmReading,
    List<MaintenanceItem>? items,
    double? overallDiscount,
    double? taxPercent,
    bool? perItemTax,
    int? gstRules,
    bool? interState,
    String? placeOfSupply,
    int? validityDays,
    QuotationStatus? status,
    String? notes,
    DateTime? createdAt,
    DateTime? validUntil,
  }) {
    return Quotation(
      id: id ?? this.id,
      quotationNumber: quotationNumber ?? this.quotationNumber,
      customerId: customerId ?? this.customerId,
      vehicleId: vehicleId ?? this.vehicleId,
      kmReading: kmReading ?? this.kmReading,
      items: items ?? this.items,
      overallDiscount: overallDiscount ?? this.overallDiscount,
      taxPercent: taxPercent ?? this.taxPercent,
      perItemTax: perItemTax ?? this.perItemTax,
      gstRules: gstRules ?? this.gstRules,
      interState: interState ?? this.interState,
      placeOfSupply: placeOfSupply ?? this.placeOfSupply,
      validityDays: validityDays ?? this.validityDays,
      status: status ?? this.status,
      notes: notes ?? this.notes,
      createdAt: createdAt ?? this.createdAt,
      validUntil: validUntil ?? this.validUntil,
    );
  }
}
