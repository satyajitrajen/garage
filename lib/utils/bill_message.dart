import '../data/api/api_config.dart';
import '../data/garage_profile.dart';
import '../models/customer.dart';
import '../models/invoice.dart';
import '../models/payment.dart';
import '../models/vehicle.dart';
import 'bill_parties.dart';
import 'currency_formatter.dart';
import 'date_formatter.dart';
import 'gst_rules.dart';

/// Web page of [invoice] for the customer, or null when it has none. The
/// backend serves it (`publicBill` in Go), always showing the current balance.
String? billLink(Invoice invoice) {
  final token = invoice.shareToken ?? '';
  if (token.isEmpty) return null;
  return '${ApiConfig.baseUrl.replaceAll(RegExp(r'/+$'), '')}/bill/$token';
}

/// The message sent along with a bill's PDF. With [received] it is a receipt
/// for that payment instead of a request to pay.
String billMessage({
  required Invoice invoice,
  required GarageProfile profile,
  Customer? customer,
  Vehicle? vehicle,
  Payment? received,
}) {
  final garage = profile.name.trim();
  final docType = billDocType(
    sellerOnBill(invoice, profile),
    taxed: invoice.taxBreakdown.isNotEmpty,
  ).toLowerCase();
  final name = customer?.name.trim() ?? '';
  final upiId = profile.upiId.trim();
  final ref = received?.transactionRef?.trim() ?? '';
  final link = billLink(invoice);
  final cancelled = invoice.status == InvoiceStatus.cancelled;
  final due = invoice.balanceDue;
  final paid = invoice.totalPaidAmount;
  final money = CurrencyFormatter.formatBill;

  return [
    name.isEmpty ? 'Hello,' : 'Hello $name,',
    '',
    if (cancelled)
      'Your $docType ${invoice.invoiceNumber} from $garage has been cancelled.'
    else if (received != null) ...[
      'We have received your payment of ${money(received.amount)}'
          '${_paidHow(received.mode)}${ref.isEmpty ? '' : ' (ref $ref)'}. '
          'Thank you!',
      'Your updated $docType ${invoice.invoiceNumber} is attached.',
    ] else
      'Thank you for choosing $garage. '
          'Your $docType ${invoice.invoiceNumber} is attached.',
    '',
    if (vehicle != null) 'Vehicle: ${vehicle.registrationNumber}',
    'Total: ${money(invoice.grandTotal)}',
    if (!cancelled)
      if (due > 0) ...[
        if (paid > 0) 'Paid so far: ${money(paid)}',
        'Balance due: ${money(due)}',
        if (invoice.dueDate != null)
          'Pay by: ${AppDateFormatter.formatDate(invoice.dueDate!)}',
        if (upiId.isNotEmpty) ...[
          '',
          link == null
              ? 'To pay by UPI, scan the QR code in the PDF or use UPI ID: $upiId'
              : 'To pay by UPI, open the link below, scan the QR code in the '
                    'PDF, or use UPI ID: $upiId',
        ],
      ] else
        'Paid in full',
    if (link != null) ...['', 'View invoice online: $link'],
    '',
    garage,
  ].join('\n');
}

String _paidHow(PaymentMode mode) => switch (mode) {
  PaymentMode.cash => ' in cash',
  PaymentMode.upi => ' by UPI',
  PaymentMode.card => ' by card',
  PaymentMode.bankTransfer => ' by bank transfer',
  PaymentMode.cheque => ' by cheque',
  PaymentMode.other => '',
};
