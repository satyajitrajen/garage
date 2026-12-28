import 'package:flutter/material.dart';
import 'package:garage_manager/theme/app_fonts.dart';
import 'package:provider/provider.dart';
import '../../widgets/whatsapp_icon.dart';
import '../../widgets/permission_gate.dart';
import '../../utils/permissions.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../models/invoice.dart';
import '../../models/maintenance_item.dart';
import '../../providers/garage_provider.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_palette.dart';
import '../../utils/app_snack_bar.dart';
import '../../utils/phone_format.dart';
import '../../utils/bill_parties.dart';
import '../../utils/currency_formatter.dart';
import '../../utils/gst_rules.dart';
import '../../utils/send_bill.dart';
import '../../utils/upi_link.dart';
import '../../utils/date_formatter.dart';
import '../../utils/payment_mode_display.dart';
import '../../utils/quantity_formatter.dart';
import '../payments/payment_collection_screen.dart';
import '../../theme/app_text.dart';
import '../../utils/error_message.dart';
import '../../utils/grouped_number.dart';

class InvoicePreviewScreen extends StatefulWidget {
  final String invoiceId;

  const InvoicePreviewScreen({super.key, required this.invoiceId});

  @override
  State<InvoicePreviewScreen> createState() => _InvoicePreviewScreenState();
}

class _InvoicePreviewScreenState extends State<InvoicePreviewScreen> {
  /// The send/save action in progress. The Android share sheet can take
  /// seconds to appear, so all three are disabled until it has finished.
  BillAction? _running;

  @override
  Widget build(BuildContext context) {
    final invoiceId = widget.invoiceId;
    final provider = Provider.of<GarageProvider>(context);
    final invoice = provider.getInvoiceById(invoiceId);

    if (invoice == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Bill')),
        body: const Center(child: Text('Bill not found')),
      );
    }

    final customer = buyerOnBill(
      invoice,
      provider.getCustomerById(invoice.customerId),
    );
    final vehicle = provider.getVehicleById(invoice.vehicleId);
    final profile = sellerOnBill(invoice, provider.profile);
    final palette = context.palette;
    final docType = billDocType(
      profile,
      taxed: invoice.taxBreakdown.isNotEmpty,
    );
    final place = stateLabel(invoice.placeOfSupply);
    final customerGstin = customer?.gstin?.trim();
    final notesText = invoice.notes?.trim() ?? '';
    final termsText = invoice.termsAndConditions?.trim() ?? '';
    final payLink = upiPayLink(invoice, provider.profile);
    VoidCallback? send(BillAction action) =>
        _running != null ? null : () => _send(action, invoice);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          invoice.invoiceNumber,
          style: AppFonts.body(fontWeight: FontWeight.w700),
        ),
        actions: [
          IconButton(
            icon: _actionIcon(
              BillAction.share,
              const Icon(Icons.share_rounded),
            ),
            tooltip: 'Share Bill',
            onPressed: send(BillAction.share),
          ),
          // Cancel action is only meaningful while nothing has been paid and
          // the invoice is still active — paid invoices need a refund flow and
          // cancelled ones are already voided.
          if (invoice.totalPaidAmount <= 0 &&
              invoice.status != InvoiceStatus.cancelled)
            PopupMenuButton<String>(
              onSelected: (value) {
                if (value == 'cancel_invoice') {
                  _confirmCancelInvoice(context, provider, invoice);
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'cancel_invoice',
                  child: Row(
                    children: [
                      Icon(
                        Icons.cancel_outlined,
                        size: 18,
                        color: palette.absent,
                      ),
                      const SizedBox(width: 8),
                      const Text('Cancel bill'),
                    ],
                  ),
                ),
              ],
            ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            // Tax Invoice Paper Card
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: palette.paperBg,
                borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                border: Border.all(color: palette.border),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.04),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // -- Document header: seller on the left, invoice facts on
                  // the right, the way a printed GST tax invoice reads. --
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              profile.name,
                              style: AppFonts.body(
                                fontSize: AppText.title,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            for (final line in [
                              profile.tagline,
                              [
                                profile.addressLine,
                                profile.city,
                              ].where((e) => e.trim().isNotEmpty).join(', '),
                              if (profile.phone.trim().isNotEmpty)
                                'Ph ${formatPhone(profile.phone)}',
                              if (profile.email.trim().isNotEmpty)
                                profile.email,
                            ].where((e) => e.trim().isNotEmpty))
                              Text(
                                line,
                                style: AppFonts.body(
                                  fontSize: AppText.label,
                                  color: palette.textSecondary,
                                ),
                              ),
                            if (profile.gstin.trim().isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text(
                                  'GSTIN ${profile.gstin}',
                                  style: AppFonts.body(
                                    fontSize: AppText.label,
                                    fontWeight: FontWeight.w600,
                                    color: palette.textPrimary,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      // Invoice facts shrink to fit next to a long seller
                      // block on narrow screens / large text.
                      Flexible(
                        // Align pins the block to the card's right edge;
                        // without it the loose slot left it mid-card.
                        child: Align(
                          alignment: Alignment.topRight,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.topRight,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                // Only a GST-registered garage can issue a tax
                                // invoice; without a GSTIN this is a plain bill.
                                Text(
                                  docType,
                                  style: AppFonts.body(
                                    fontSize: AppText.label,
                                    color: palette.textMuted,
                                  ),
                                ),
                                Text(
                                  invoice.invoiceNumber,
                                  style: AppFonts.body(
                                    fontSize: AppText.body,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                _metaLine(
                                  'Date',
                                  AppDateFormatter.formatDate(
                                    invoice.invoiceDate,
                                  ),
                                  palette,
                                ),
                                // Settled bills don't need a pay-by date.
                                if (invoice.dueDate != null &&
                                    invoice.balanceDue > 0)
                                  _metaLine(
                                    'Pay by',
                                    AppDateFormatter.formatDate(
                                      invoice.dueDate!,
                                    ),
                                    palette,
                                    color: invoice.isOverdue
                                        ? palette.absent
                                        : null,
                                  ),
                                if (invoice.jobCardId != null)
                                  _metaLine(
                                    'Job card',
                                    provider
                                            .getJobCardById(invoice.jobCardId!)
                                            ?.jobCardNumber ??
                                        '—',
                                    palette,
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Divider(),
                  const SizedBox(height: 12),

                  // Bill To (Customer) & Vehicle Specs
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Billed to',
                              style: AppFonts.body(
                                fontSize: AppText.label,
                                color: palette.textMuted,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              customer?.name ?? '',
                              style: AppFonts.body(
                                fontSize: AppText.subtitle,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              formatPhone(customer?.phone ?? ''),
                              style: AppFonts.body(
                                fontSize: AppText.caption,
                                color: palette.textSecondary,
                              ),
                            ),
                            if (customer?.address != null)
                              Text(
                                customer!.address!,
                                style: AppFonts.body(
                                  fontSize: AppText.label,
                                  color: palette.textMuted,
                                ),
                                maxLines: 2,
                              ),
                            if (customerGstin != null &&
                                customerGstin.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                'GSTIN: $customerGstin',
                                style: AppFonts.body(
                                  fontSize: AppText.label,
                                  fontWeight: FontWeight.w600,
                                  color: palette.textSecondary,
                                ),
                              ),
                            ],
                            if (place != null)
                              Text(
                                'Place of supply: $place',
                                style: AppFonts.body(
                                  fontSize: AppText.label,
                                  color: palette.textSecondary,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              'Vehicle',
                              style: AppFonts.body(
                                fontSize: AppText.label,
                                color: palette.textMuted,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              vehicle?.registrationNumber ?? '',
                              style: AppFonts.body(
                                fontSize: AppText.subtitle,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.5,
                              ),
                            ),
                            Text(
                              vehicle?.displayName ?? "",
                              style: AppFonts.body(
                                fontSize: AppText.caption,
                                color: palette.textSecondary,
                              ),
                            ),
                            Text(
                              '${groupDigits(invoice.kmReading)} km',
                              style: AppFonts.body(
                                fontSize: AppText.label,
                                color: palette.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Table Header
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: palette.paperHeaderBg,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 4,
                          child: Text(
                            'Item',
                            style: AppFonts.body(
                              fontSize: AppText.label,
                              fontWeight: FontWeight.w700,
                              color: palette.textSecondary,
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 1,
                          child: Text(
                            'Qty',
                            textAlign: TextAlign.center,
                            style: AppFonts.body(
                              fontSize: AppText.label,
                              fontWeight: FontWeight.w700,
                              color: palette.textSecondary,
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: Text(
                            'Rate',
                            textAlign: TextAlign.right,
                            style: AppFonts.body(
                              fontSize: AppText.label,
                              fontWeight: FontWeight.w700,
                              color: palette.textSecondary,
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: Text(
                            'Amount',
                            textAlign: TextAlign.right,
                            style: AppFonts.body(
                              fontSize: AppText.label,
                              fontWeight: FontWeight.w700,
                              color: palette.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),

                  // Table Rows
                  ...invoice.items.asMap().entries.map((entry) {
                    final index = entry.key + 1;
                    final item = entry.value;
                    return Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            flex: 4,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '$index. ${item.name}',
                                  style: AppFonts.body(
                                    fontSize: AppText.body,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  [
                                    item.isLabour
                                        ? 'Labour Charge'
                                        : 'Part • ${item.category.displayName}',
                                    ?item.hsnLabel,
                                    ?item.discountLabel,
                                  ].join(' • '),
                                  style: AppFonts.body(
                                    fontSize: AppText.label,
                                    color: palette.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            flex: 1,
                            child: Text(
                              formatQuantity(item.quantity),
                              textAlign: TextAlign.center,
                              style: AppFonts.body(fontSize: AppText.caption),
                            ),
                          ),
                          Expanded(
                            flex: 2,
                            child: Text(
                              CurrencyFormatter.formatBill(item.unitPrice),
                              textAlign: TextAlign.right,
                              style: AppFonts.body(fontSize: AppText.caption),
                            ),
                          ),
                          Expanded(
                            flex: 2,
                            child: Text(
                              CurrencyFormatter.formatBill(item.taxableAmount),
                              textAlign: TextAlign.right,
                              style: AppFonts.body(
                                fontSize: AppText.body,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                  const Divider(height: 24),

                  // Financial Breakdown
                  _buildSummaryRow(
                    'Parts',
                    CurrencyFormatter.formatBill(invoice.partsSubtotal),
                  ),
                  const SizedBox(height: 4),
                  _buildSummaryRow(
                    'Labour',
                    CurrencyFormatter.formatBill(invoice.labourSubtotal),
                  ),
                  const SizedBox(height: 4),
                  if (invoice.discountAmount > 0) ...[
                    _buildSummaryRow(
                      'Discount applied',
                      '- ${CurrencyFormatter.formatBill(invoice.discountAmount)}',
                      color: palette.paid,
                    ),
                    const SizedBox(height: 4),
                  ],
                  if (invoice.taxLines.isNotEmpty) ...[
                    _buildSummaryRow(
                      'Taxable value',
                      CurrencyFormatter.formatBill(invoice.taxableSubtotal),
                    ),
                    const SizedBox(height: 4),
                  ],
                  for (final line in invoice.taxLines) ...[
                    _buildSummaryRow(
                      line.label,
                      CurrencyFormatter.formatBill(line.amount),
                    ),
                    const SizedBox(height: 4),
                  ],
                  const Divider(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Total',
                        style: AppFonts.body(
                          fontSize: AppText.title,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            CurrencyFormatter.formatBill(invoice.grandTotal),
                            style: AppFonts.body(
                              fontSize: AppText.headline,
                              fontWeight: FontWeight.w700,
                              // Neutral: Paid / Balance due rows below carry the status colour.
                              color: palette.textPrimary,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Paid',
                        style: AppFonts.body(
                          fontSize: AppText.body,
                          color: palette.paid,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          CurrencyFormatter.formatBill(invoice.totalPaidAmount),
                          textAlign: TextAlign.end,
                          style: AppFonts.body(
                            fontSize: AppText.title,
                            fontWeight: FontWeight.w700,
                            color: palette.paid,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          'Balance due',
                          style: AppFonts.body(
                            fontSize: AppText.body,
                            color: invoice.balanceDue > 0
                                ? palette.pending
                                : palette.paid,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          CurrencyFormatter.formatBill(invoice.balanceDue),
                          textAlign: TextAlign.end,
                          style: AppFonts.body(
                            fontSize: AppText.title,
                            fontWeight: FontWeight.w700,
                            color: invoice.balanceDue > 0
                                ? palette.pending
                                : palette.paid,
                          ),
                        ),
                      ),
                    ],
                  ),
                  // The due date is the "Pay by" line in the header.
                  const SizedBox(height: 16),

                  // Pay by UPI: only while something is owed and the garage
                  // has a UPI ID; the QR carries the exact balance.
                  if (payLink != null) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        border: Border.all(color: palette.border),
                        borderRadius: BorderRadius.circular(
                          AppDimens.radiusBadge,
                        ),
                      ),
                      child: Row(
                        children: [
                          QrImageView(
                            data: payLink,
                            size: 96,
                            padding: EdgeInsets.zero,
                            backgroundColor: Colors.white,
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Scan to pay ${CurrencyFormatter.formatBill(invoice.balanceDue)}',
                                  style: AppFonts.body(
                                    fontSize: AppText.body,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'UPI · ${profile.upiId.trim()}',
                                  style: AppFonts.body(
                                    fontSize: AppText.label,
                                    color: palette.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],

                  // Payment Logs if any
                  if (invoice.payments.isNotEmpty) ...[
                    Text(
                      'Payment history',
                      style: AppFonts.body(
                        fontSize: AppText.caption,
                        fontWeight: FontWeight.w700,
                        color: palette.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    ...invoice.payments.map((p) {
                      return Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: palette.paid.withOpacity(0.08),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                [
                                  // Compact label so "UPI / QR / GPay" and
                                  // friends don't crowd the one-line row.
                                  p.mode.label,
                                  AppDateFormatter.formatDate(p.paymentDate),
                                  if (p.transactionRef?.trim().isNotEmpty ??
                                      false)
                                    'ref ${p.transactionRef!.trim()}',
                                  if (p.receivedBy?.trim().isNotEmpty ?? false)
                                    'by ${p.receivedBy!.trim()}',
                                ].join(' • '),
                                style: AppFonts.body(
                                  fontSize: AppText.label,
                                  fontWeight: FontWeight.w500,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            Text(
                              CurrencyFormatter.formatBill(p.amount),
                              style: AppFonts.body(
                                fontSize: AppText.caption,
                                fontWeight: FontWeight.w700,
                                color: palette.paid,
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                  for (final line in [
                    if (docType == 'Bill of supply') compositionNote,
                    if (place != null) 'Tax payable on reverse charge: No',
                  ])
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        line,
                        style: AppFonts.body(
                          fontSize: AppText.label,
                          color: palette.textSecondary,
                        ),
                      ),
                    ),
                  // Notes & Terms — printed at the foot of the bill only
                  // when the garage configured them.
                  if (notesText.isNotEmpty || termsText.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    if (notesText.isNotEmpty) ...[
                      Text(
                        'Notes',
                        style: AppFonts.body(
                          fontSize: AppText.caption,
                          fontWeight: FontWeight.w700,
                          color: palette.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        notesText,
                        style: AppFonts.body(
                          fontSize: AppText.label,
                          height: 1.4,
                          color: palette.textSecondary,
                        ),
                      ),
                    ],
                    if (termsText.isNotEmpty) ...[
                      if (notesText.isNotEmpty) const SizedBox(height: 10),
                      Text(
                        'Terms & Conditions',
                        style: AppFonts.body(
                          fontSize: AppText.caption,
                          fontWeight: FontWeight.w700,
                          color: palette.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        termsText,
                        style: AppFonts.body(
                          fontSize: AppText.label,
                          height: 1.4,
                          color: palette.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Send the bill the way garages actually do: straight to the
            // customer's WhatsApp, or any app through the share sheet.
            if (invoice.status != InvoiceStatus.cancelled) ...[
              Row(
                children: [
                  if (customer != null &&
                      customer.effectiveWhatsApp.trim().isNotEmpty) ...[
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: send(BillAction.whatsapp),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 48),
                          foregroundColor: whatsAppGreenDark,
                          side: const BorderSide(color: whatsAppGreen),
                        ),
                        icon: _actionIcon(
                          BillAction.whatsapp,
                          const WhatsAppIcon(size: 18),
                        ),
                        label: const Text('WhatsApp'),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: send(BillAction.share),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                      ),
                      icon: _actionIcon(
                        BillAction.share,
                        const Icon(Icons.ios_share_rounded, size: 18),
                      ),
                      label: const Text('Share'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
            ],
            // Also for cancelled bills: the PDF is marked CANCELLED.
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: send(BillAction.download),
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                icon: _actionIcon(
                  BillAction.download,
                  const Icon(Icons.download_rounded, size: 18),
                ),
                label: const Text('Download PDF'),
              ),
            ),
            const SizedBox(height: 12),

            // Bottom Action: cancelled invoices branch first — their balance
            // is zeroed by design, so the paid/settled banner below would
            // otherwise claim a voided bill was "paid in full".
            if (invoice.status == InvoiceStatus.cancelled) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(
                  color: palette.cancelled.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(AppDimens.radiusBadge),
                  border: Border.all(color: palette.cancelled.withOpacity(0.4)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.cancel_rounded,
                      color: palette.cancelled,
                      size: 22,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Bill Cancelled',
                      style: AppFonts.body(
                        fontSize: AppText.title,
                        fontWeight: FontWeight.w700,
                        color: palette.cancelled,
                      ),
                    ),
                  ],
                ),
              ),
            ] else if (invoice.balanceDue > 0) ...[
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () {
                    if (!ensurePermission(
                      context,
                      Permissions.paymentsRecord,
                    )) {
                      return;
                    }
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            PaymentCollectionScreen(invoice: invoice),
                      ),
                    );
                  },
                  icon: const Icon(Icons.payments_rounded),
                  label: Text(
                    'Record payment · ${CurrencyFormatter.formatBill(invoice.balanceDue)} due',
                  ),
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    backgroundColor: palette.primary,
                    foregroundColor: palette.onPrimary,
                  ),
                ),
              ),
            ] else ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(
                  color: palette.paid.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(AppDimens.radiusBadge),
                  border: Border.all(color: palette.paid.withOpacity(0.4)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.check_circle_rounded,
                      color: palette.paid,
                      size: 22,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Paid in full',
                        textAlign: TextAlign.center,
                        style: AppFonts.body(
                          fontSize: AppText.title,
                          fontWeight: FontWeight.w700,
                          color: palette.paid,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 80),
          ],
        ),
      ),
    );
  }

  /// [icon], or a spinner while [action] is running.
  Widget _actionIcon(BillAction action, Widget icon) => _running != action
      ? icon
      : const SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(strokeWidth: 2),
        );

  Future<void> _send(BillAction action, Invoice invoice) async {
    setState(() => _running = action);
    try {
      await sendBill(context, action, invoice);
    } finally {
      if (mounted) setState(() => _running = null);
    }
  }

  void _confirmCancelInvoice(
    BuildContext context,
    GarageProvider provider,
    Invoice invoice,
  ) {
    if (!ensurePermission(context, Permissions.invoicesManage)) return;
    showDialog(
      context: context,
      builder: (ctx) {
        final palette = ctx.palette;
        return AlertDialog(
          title: const Text('Cancel Bill?'),
          content: const Text('Cancel this bill? This cannot be undone.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Keep Bill'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: palette.pending,
                foregroundColor: palette.onPrimary,
              ),
              onPressed: () async {
                try {
                  await provider.cancelInvoice(invoice.id);
                  if (!ctx.mounted) return;
                  Navigator.pop(ctx);
                  if (!mounted) return;
                  showAppSnackBar(
                    context,
                    'Bill ${invoice.invoiceNumber} cancelled',
                    type: SnackBarType.error,
                  );
                } catch (e) {
                  if (!ctx.mounted) return;
                  Navigator.pop(ctx);
                  if (!mounted) return;
                  showAppSnackBar(
                    context,
                    errorMessage(e),
                    type: SnackBarType.error,
                  );
                }
              },
              child: const Text('Cancel Bill'),
            ),
          ],
        );
      },
    );
  }

  Widget _metaLine(
    String label,
    String value,
    AppPalette palette, {
    Color? color,
  }) => Text.rich(
    TextSpan(
      children: [
        TextSpan(
          text: '$label  ',
          style: AppFonts.body(color: palette.textMuted),
        ),
        TextSpan(
          text: value,
          style: AppFonts.body(
            color: color ?? palette.textPrimary,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    ),
    style: const TextStyle(fontSize: AppText.label),
  );

  Widget _buildSummaryRow(String label, String value, {Color? color}) {
    final palette = context.palette;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            style: AppFonts.body(
              fontSize: AppText.caption,
              color: palette.textSecondary,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: AppFonts.body(
              fontSize: AppText.body,
              fontWeight: FontWeight.w600,
              color: color ?? palette.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}
