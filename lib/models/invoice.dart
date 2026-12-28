import '../utils/gst_rules.dart';
import 'maintenance_item.dart';
import 'payment.dart';

enum InvoiceStatus { paid, partial, pending, cancelled }

extension InvoiceStatusExtension on InvoiceStatus {
  String get displayName {
    switch (this) {
      case InvoiceStatus.paid:
        return 'Paid';
      case InvoiceStatus.partial:
        return 'Partially Paid';
      case InvoiceStatus.pending:
        return 'Pending';
      case InvoiceStatus.cancelled:
        return 'Cancelled';
    }
  }
}

/// The garage's legal details as they were when a bill was issued.
typedef BillSeller = ({
  String name,
  String addressLine,
  String city,
  String gstin,
  bool compositionScheme,
});

/// The customer's legal details as they were when a bill was issued.
typedef BillBuyer = ({String name, String address, String gstin});

class Invoice {
  final String id;
  final String invoiceNumber; // e.g. INV-2026-0101
  final String? jobCardId;
  final String customerId;
  final String vehicleId;
  final int kmReading;
  final List<MaintenanceItem> items;
  final double discountAmount;

  /// Document-level GST rate. Only used by legacy invoices
  /// ([perItemTax] false); newer invoices tax each line at its own rate.
  final double taxPercent;
  final bool perItemTax;

  /// Which tax math applies, see [currentGstRules]. 0 on older documents,
  /// whose totals must not change.
  final int gstRules;

  /// Supplied to another state: IGST instead of CGST + SGST. Decided by the
  /// server, like [placeOfSupply] (a GST state code, or blank).
  final bool interState;
  final String placeOfSupply;
  final List<Payment> payments;
  final DateTime invoiceDate;
  final DateTime? dueDate;
  final DateTime? cancelledAt;
  final String? notes;
  final String? termsAndConditions;

  /// Opens the public page of this invoice, see `billLink`. Assigned by the
  /// server; null in mock mode and with servers that don't have the page yet.
  final String? shareToken;

  /// Details frozen by the server when the bill was issued; null in mock mode
  /// and with older servers. Read them through `sellerOnBill`/`buyerOnBill`.
  final BillSeller? seller;
  final BillBuyer? buyer;

  Invoice({
    required this.id,
    required this.invoiceNumber,
    this.jobCardId,
    required this.customerId,
    required this.vehicleId,
    required this.kmReading,
    required this.items,
    this.discountAmount = 0.0,
    this.taxPercent = 18.0,
    this.perItemTax = false,
    this.gstRules = 0,
    this.interState = false,
    this.placeOfSupply = '',
    List<Payment>? payments,
    DateTime? invoiceDate,
    this.dueDate,
    this.cancelledAt,
    this.notes,
    this.termsAndConditions,
    this.shareToken,
    this.seller,
    this.buyer,
  }) : payments = payments ?? [],
       invoiceDate = invoiceDate ?? DateTime.now();

  late final GstTotals _totals = GstTotals(
    items: items,
    discount: discountAmount,
    taxPercent: taxPercent,
    perItemTax: perItemTax,
    gstRules: gstRules,
    interState: interState,
    placeOfSupply: placeOfSupply,
  );

  double get partsSubtotal => _totals.parts;
  double get labourSubtotal => _totals.labour;
  double get grossSubtotal => partsSubtotal + labourSubtotal;
  double get taxableSubtotal => _totals.taxable;

  /// Tax per GST rate (rate → amount), after the document discount is spread
  /// pro-rata across lines. Legacy invoices have a single entry.
  Map<double, double> get taxBreakdown => _totals.tax;

  /// The taxes as printed on the bill: CGST + SGST, or IGST.
  List<TaxLine> get taxLines => _totals.lines;
  double get totalTaxAmount => _totals.totalTax;
  double get grandTotal => _totals.grand;

  double get totalPaidAmount => payments.fold(0.0, (sum, p) => sum + p.amount);

  /// Raw balance ignores cancellation. It exists because [balanceDue] reads
  /// [status] (to zero out cancelled invoices) while [status] needs the
  /// balance to classify the invoice — calling [balanceDue] there would
  /// recurse forever.
  double get _rawBalanceDue =>
      (grandTotal - totalPaidAmount).clamp(0, double.infinity);

  double get balanceDue =>
      status == InvoiceStatus.cancelled ? 0 : _rawBalanceDue;

  InvoiceStatus get status {
    if (cancelledAt != null) return InvoiceStatus.cancelled;
    if (_rawBalanceDue <= 0.01) {
      return InvoiceStatus.paid;
    } else if (totalPaidAmount > 0) {
      return InvoiceStatus.partial;
    }
    return InvoiceStatus.pending;
  }

  /// An invoice is overdue when all four conditions hold: it has a [dueDate],
  /// it is not cancelled, [balanceDue] is still positive, and the due date is
  /// before the current instant. That last check is timestamp-based, so a due
  /// date later today does not trigger until the moment actually passes.
  /// Cancelled invoices zero out their balance and fully paid ones owe
  /// nothing, so the flag can never appear on either.
  bool get isOverdue {
    final due = dueDate;
    return due != null &&
        status != InvoiceStatus.cancelled &&
        balanceDue > 0 &&
        due.isBefore(DateTime.now());
  }

  Invoice copyWith({
    String? id,
    String? invoiceNumber,
    String? jobCardId,
    bool clearJobCardId = false,
    String? customerId,
    String? vehicleId,
    int? kmReading,
    List<MaintenanceItem>? items,
    double? discountAmount,
    double? taxPercent,
    bool? perItemTax,
    int? gstRules,
    bool? interState,
    String? placeOfSupply,
    List<Payment>? payments,
    DateTime? invoiceDate,
    DateTime? dueDate,
    bool clearDueDate = false,
    DateTime? cancelledAt,
    String? notes,
    bool clearNotes = false,
    String? termsAndConditions,
    bool clearTerms = false,
  }) {
    return Invoice(
      id: id ?? this.id,
      invoiceNumber: invoiceNumber ?? this.invoiceNumber,
      jobCardId: clearJobCardId ? null : (jobCardId ?? this.jobCardId),
      customerId: customerId ?? this.customerId,
      vehicleId: vehicleId ?? this.vehicleId,
      kmReading: kmReading ?? this.kmReading,
      items: items ?? this.items,
      discountAmount: discountAmount ?? this.discountAmount,
      taxPercent: taxPercent ?? this.taxPercent,
      perItemTax: perItemTax ?? this.perItemTax,
      gstRules: gstRules ?? this.gstRules,
      interState: interState ?? this.interState,
      placeOfSupply: placeOfSupply ?? this.placeOfSupply,
      payments: payments ?? this.payments,
      invoiceDate: invoiceDate ?? this.invoiceDate,
      dueDate: clearDueDate ? null : (dueDate ?? this.dueDate),
      cancelledAt: cancelledAt ?? this.cancelledAt,
      notes: clearNotes ? null : (notes ?? this.notes),
      termsAndConditions: clearTerms
          ? null
          : (termsAndConditions ?? this.termsAndConditions),
      shareToken: shareToken,
      seller: seller,
      buyer: buyer,
    );
  }
}
