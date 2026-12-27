import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../models/invoice.dart';
import '../models/payment.dart';
import '../providers/garage_provider.dart';
import 'app_snack_bar.dart';
import 'bill_message.dart';
import 'contact_actions.dart';
import 'invoice_pdf.dart';

enum BillAction { whatsapp, share, download }

/// Builds the PDF of [invoice] and hands it to WhatsApp, the share sheet or
/// the device's storage. With [received] the message is a receipt for that
/// payment.
Future<void> sendBill(
  BuildContext context,
  BillAction action,
  Invoice invoice, {
  Payment? received,
}) async {
  final provider = context.read<GarageProvider>();
  final profile = provider.profile;
  final customer = provider.getCustomerById(invoice.customerId);
  final vehicle = provider.getVehicleById(invoice.vehicleId);
  final fileName = invoicePdfFileName(invoice);
  final message = billMessage(
    invoice: invoice,
    profile: profile,
    customer: customer,
    vehicle: vehicle,
    received: received,
  );

  final Uint8List pdf;
  try {
    pdf = await buildInvoicePdf(
      invoice: invoice,
      profile: profile,
      customer: customer,
      vehicle: vehicle,
      jobCardNumber: invoice.jobCardId == null
          ? null
          : provider.getJobCardById(invoice.jobCardId!)?.jobCardNumber,
    );
  } catch (e, stack) {
    debugPrint('Bill PDF failed: $e\n$stack');
    if (!context.mounted) return;
    showAppSnackBar(
      context,
      'Could not create the PDF. Please try again.',
      type: SnackBarType.error,
    );
    return;
  }
  if (!context.mounted) return;
  switch (action) {
    case BillAction.whatsapp:
      await ContactActions.whatsappPdf(
        context,
        customer?.effectiveWhatsApp ?? '',
        pdf: pdf,
        fileName: fileName,
        message: message,
      );
    case BillAction.share:
      await ContactActions.sharePdf(
        context,
        pdf: pdf,
        fileName: fileName,
        message: message,
      );
    case BillAction.download:
      await ContactActions.downloadPdf(context, pdf: pdf, fileName: fileName);
  }
}
