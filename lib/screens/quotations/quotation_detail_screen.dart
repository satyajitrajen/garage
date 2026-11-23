import 'package:flutter/material.dart';
import 'package:garage_manager/theme/app_fonts.dart';
import 'package:provider/provider.dart';
import '../../utils/phone_format.dart';
import '../../models/quotation.dart';
import '../../models/maintenance_item.dart';
import '../../providers/garage_provider.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_palette.dart';
import '../../utils/app_snack_bar.dart';
import '../../utils/contact_actions.dart';
import '../../utils/currency_formatter.dart';
import '../../utils/gst_lines.dart';
import '../../utils/date_formatter.dart';
import '../../utils/quantity_formatter.dart';
import '../../widgets/status_badge.dart';
import '../job_cards/job_card_detail_screen.dart';
import '../invoices/invoice_preview_screen.dart';
import 'create_quotation_screen.dart';
import '../../theme/app_text.dart';
import '../../utils/error_message.dart';
import '../../utils/grouped_number.dart';

class QuotationDetailScreen extends StatefulWidget {
  final String quotationId;

  const QuotationDetailScreen({super.key, required this.quotationId});

  @override
  State<QuotationDetailScreen> createState() => _QuotationDetailScreenState();
}

class _QuotationDetailScreenState extends State<QuotationDetailScreen> {
  /// Busy latch shared by both conversions: each also flips the quotation's
  /// status, so a second conversion racing the first could double-bill or
  /// double-open the same estimate.
  bool _isConverting = false;

  Future<void> _convertJobCard(BuildContext context, Quotation quote) async {
    if (_isConverting) return;
    final provider = Provider.of<GarageProvider>(context, listen: false);
    setState(() => _isConverting = true);
    try {
      final jobCard = await provider.convertQuotationToJobCard(quote);
      if (!context.mounted) return;

      showAppSnackBar(
        context,
        'Converted to Job Card #${jobCard.jobCardNumber}!',
        type: SnackBarType.success,
      );

      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(
          builder: (_) => JobCardDetailScreen(jobCardId: jobCard.id),
        ),
        (route) => route.isFirst,
      );
    } on ConversionPartialException catch (e) {
      if (!context.mounted) return;
      showAppSnackBar(context, e.message, type: SnackBarType.error);
      if (e.jobCardId == null) return;
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(
          builder: (_) => JobCardDetailScreen(jobCardId: e.jobCardId!),
        ),
        (route) => route.isFirst,
      );
    } catch (e) {
      if (!context.mounted) return;
      showAppSnackBar(context, errorMessage(e), type: SnackBarType.error);
    } finally {
      if (mounted) setState(() => _isConverting = false);
    }
  }

  Future<void> _convertInvoice(BuildContext context, Quotation quote) async {
    if (_isConverting) return;
    final provider = Provider.of<GarageProvider>(context, listen: false);
    setState(() => _isConverting = true);
    try {
      final invoice = await provider.convertQuotationToInvoice(quote);
      if (!context.mounted) return;
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(
          builder: (_) => InvoicePreviewScreen(invoiceId: invoice.id),
        ),
        (route) => route.isFirst,
      );
    } on ConversionPartialException catch (e) {
      if (!context.mounted) return;
      showAppSnackBar(context, e.message, type: SnackBarType.error);
      if (e.invoiceId == null) return;
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(
          builder: (_) => InvoicePreviewScreen(invoiceId: e.invoiceId!),
        ),
        (route) => route.isFirst,
      );
    } catch (e) {
      if (!context.mounted) return;
      showAppSnackBar(context, errorMessage(e), type: SnackBarType.error);
    } finally {
      if (mounted) setState(() => _isConverting = false);
    }
  }

  Future<void> _editQuotation(BuildContext context, Quotation quote) async {
    final provider = Provider.of<GarageProvider>(context, listen: false);
    final customer = provider.getCustomerById(quote.customerId);
    final vehicle = provider.getVehicleById(quote.vehicleId);
    if (customer == null || vehicle == null) {
      showAppSnackBar(
        context,
        'Customer or vehicle for this estimate no longer exists',
        type: SnackBarType.error,
      );
      return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CreateQuotationScreen(
          customer: customer,
          vehicle: vehicle,
          existing: quote,
        ),
      ),
    );
    // The quotation is re-read from the provider on every build, so the
    // notifyListeners() fired by updateQuotation refreshes this screen.
  }

  Future<void> _approveQuotation(BuildContext context, Quotation quote) async {
    final provider = Provider.of<GarageProvider>(context, listen: false);
    try {
      await provider.updateQuotationStatus(quote.id, QuotationStatus.approved);
      if (!context.mounted) return;
      showAppSnackBar(
        context,
        'Estimate #${quote.quotationNumber} approved',
        type: SnackBarType.success,
      );
    } catch (e) {
      if (!context.mounted) return;
      showAppSnackBar(context, errorMessage(e), type: SnackBarType.error);
    }
  }

  Future<void> _declineQuotation(BuildContext context, Quotation quote) async {
    final provider = Provider.of<GarageProvider>(context, listen: false);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) {
        final palette = dialogCtx.palette;
        return AlertDialog(
          title: const Text('Decline Estimate?'),
          content: Text(
            'Mark estimate #${quote.quotationNumber} as declined by the customer? This cannot be undone.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx, false),
              child: const Text('Keep Estimate'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: palette.pending,
                foregroundColor: palette.onPrimary,
              ),
              onPressed: () => Navigator.pop(dialogCtx, true),
              child: const Text('Decline'),
            ),
          ],
        );
      },
    );
    if (confirmed != true) return;

    try {
      await provider.updateQuotationStatus(quote.id, QuotationStatus.rejected);
      if (!context.mounted) return;
      showAppSnackBar(
        context,
        'Estimate #${quote.quotationNumber} declined',
        type: SnackBarType.error,
      );
    } catch (e) {
      if (!context.mounted) return;
      showAppSnackBar(context, errorMessage(e), type: SnackBarType.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<GarageProvider>(context);
    final quote = provider.quotations
        .where((q) => q.id == widget.quotationId)
        .firstOrNull;

    if (quote == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Estimate Details')),
        body: const Center(child: Text('Estimate not found')),
      );
    }

    final customer = provider.getCustomerById(quote.customerId);
    final vehicle = provider.getVehicleById(quote.vehicleId);
    final profile = provider.profile;
    final palette = context.palette;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          quote.quotationNumber,
          style: AppFonts.body(fontWeight: FontWeight.w700),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.share_rounded),
            tooltip: 'Share Estimate',
            onPressed: () async {
              final lines = [
                '${profile.name} — Estimate ${quote.quotationNumber}',
                'Customer: ${customer?.name ?? '-'}',
                if (vehicle != null) 'Vehicle: ${vehicle.registrationNumber}',
                'Estimated Total: ${CurrencyFormatter.formatBill(quote.grandTotal)}',
                'Valid until ${AppDateFormatter.formatDate(quote.validUntil)} (${quote.validityDays} days)',
              ];
              await ContactActions.shareText(
                context,
                title: 'Estimate ${quote.quotationNumber}',
                text: lines.join('\n'),
              );
              // Sharing is what actually sends the estimate: a draft only
              // becomes "Sent" here, never just by being saved.
              if (quote.status == QuotationStatus.draft) {
                try {
                  await provider.updateQuotationStatus(
                    quote.id,
                    QuotationStatus.sent,
                  );
                } catch (_) {
                  // Status is cosmetic; the share itself already happened.
                }
              }
            },
          ),
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: StatusBadge.fromQuotationStatus(quote.status),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            // Estimate Slip Card
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: palette.paperBg,
                borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                border: Border.all(color: palette.border),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.04),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Workshop Header
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      // Expanded + ellipsis so long profile strings shrink the
                      // left column instead of overflowing the letterhead row.
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              profile.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppFonts.body(
                                fontSize: AppText.title,
                                fontWeight: FontWeight.w700,
                                color: palette.primary,
                              ),
                            ),
                            if (profile.tagline.trim().isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                profile.tagline.trim(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppFonts.body(
                                  fontSize: AppText.label,
                                  fontWeight: FontWeight.w500,
                                  color: palette.textSecondary,
                                ),
                              ),
                            ],
                            const SizedBox(height: 2),
                            Text(
                              'ESTIMATE',
                              style: AppFonts.body(
                                fontSize: AppText.label,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.2,
                                color: palette.textMuted,
                              ),
                            ),
                            // Only print header lines the garage has filled
                            // in: an empty "GSTIN:" or a lone comma looks broken.
                            for (final line in [
                              if (profile.gstin.trim().isNotEmpty)
                                'GSTIN: ${profile.gstin.trim()}',
                              if ([
                                profile.addressLine,
                                profile.city,
                              ].any((p) => p.trim().isNotEmpty))
                                [profile.addressLine, profile.city]
                                    .map((p) => p.trim())
                                    .where((p) => p.isNotEmpty)
                                    .join(', '),
                              if (profile.phone.trim().isNotEmpty)
                                'Phone: ${profile.phone.trim()}',
                            ])
                              Text(
                                line,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppFonts.body(
                                  fontSize: AppText.label,
                                  color: palette.textMuted,
                                ),
                              ),
                            if (profile.email.trim().isNotEmpty)
                              Text(
                                'Email: ${profile.email.trim()}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppFonts.body(
                                  fontSize: AppText.label,
                                  color: palette.textMuted,
                                ),
                              ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            quote.quotationNumber,
                            style: AppFonts.body(
                              fontSize: AppText.subtitle,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            AppDateFormatter.formatDate(quote.createdAt),
                            style: AppFonts.body(
                              fontSize: AppText.label,
                              color: palette.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Divider(),
                  const SizedBox(height: 12),

                  // Customer & Vehicle block
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'ESTIMATE FOR:',
                              style: AppFonts.body(
                                fontSize: AppText.label,
                                fontWeight: FontWeight.w600,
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
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              'VEHICLE:',
                              style: AppFonts.body(
                                fontSize: AppText.label,
                                fontWeight: FontWeight.w600,
                                color: palette.textMuted,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              vehicle?.registrationNumber ?? '',
                              style: AppFonts.body(
                                fontSize: AppText.subtitle,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              '${vehicle?.displayName ?? ""} • ${groupDigits(quote.kmReading)} km',
                              textAlign: TextAlign.end,
                              style: AppFonts.body(
                                fontSize: AppText.caption,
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
                          flex: 3,
                          child: Text(
                            'DESCRIPTION',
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
                            'QTY',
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
                            'RATE',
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
                            'AMOUNT',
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

                  // Line Items
                  ...quote.items.map((item) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.name,
                                  style: AppFonts.body(
                                    fontSize: AppText.body,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  [
                                    item.isLabour
                                        ? 'Labour'
                                        : 'Part (${item.category.displayName})',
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

                  // Summary
                  _buildSummaryLine(
                    'Parts Subtotal',
                    CurrencyFormatter.formatBill(quote.partsSubtotal),
                    palette,
                  ),
                  _buildSummaryLine(
                    'Labour Subtotal',
                    CurrencyFormatter.formatBill(quote.labourSubtotal),
                    palette,
                  ),
                  if (quote.overallDiscount > 0)
                    _buildSummaryLine(
                      'Discount',
                      '- ${CurrencyFormatter.formatBill(quote.overallDiscount)}',
                      palette,
                      color: palette.paid,
                    ),
                  for (final line in gstLines(quote.taxBreakdown))
                    _buildSummaryLine(
                      'Estimated ${line.key}',
                      CurrencyFormatter.formatBill(line.value),
                      palette,
                    ),
                  const Divider(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          'Net Estimated Total:',
                          style: AppFonts.body(
                            fontSize: AppText.title,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          CurrencyFormatter.formatBill(quote.grandTotal),
                          style: AppFonts.body(
                            fontSize: AppText.headline,
                            fontWeight: FontWeight.w700,
                            color: palette.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Validity banner
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: palette.accent.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.info_outline_rounded,
                          size: 16,
                          color: palette.accent,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Valid until ${AppDateFormatter.formatDate(quote.validUntil)} (${quote.validityDays} days)',
                            style: AppFonts.body(
                              fontSize: AppText.caption,
                              fontWeight: FontWeight.w500,
                              color: palette.accent,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Lifecycle Actions: approved estimates can be converted; open
            // estimates (draft/sent) can still be edited, approved or
            // declined; converted/rejected estimates are locked.
            if (quote.status == QuotationStatus.approved)
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: _isConverting
                          ? null
                          : () => _convertJobCard(context, quote),
                      icon: const Icon(Icons.assignment_turned_in_rounded),
                      label: const Text('Convert to Job Card'),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        backgroundColor: palette.primary,
                        foregroundColor: palette.onPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isConverting
                          ? null
                          : () => _convertInvoice(context, quote),
                      icon: const Icon(Icons.receipt_rounded),
                      label: const Text('Bill Now'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                    ),
                  ),
                ],
              )
            else if (quote.status == QuotationStatus.draft ||
                quote.status == QuotationStatus.sent)
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _editQuotation(context, quote),
                      icon: const Icon(Icons.edit_rounded, size: 18),
                      label: const Text('Edit'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () => _approveQuotation(context, quote),
                      icon: const Icon(Icons.check_circle_rounded, size: 18),
                      label: const Text('Approve'),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        backgroundColor: palette.primary,
                        foregroundColor: palette.onPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _declineQuotation(context, quote),
                      icon: const Icon(Icons.block_rounded, size: 18),
                      label: const Text('Decline'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        foregroundColor: palette.pending,
                      ),
                    ),
                  ),
                ],
              )
            else
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: palette.textMuted.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(AppDimens.radiusBadge),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.lock_outline_rounded,
                      size: 16,
                      color: palette.textMuted,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'This estimate is ${quote.status.displayName.toLowerCase()} — no further actions',
                      style: AppFonts.body(
                        fontSize: AppText.caption,
                        fontWeight: FontWeight.w600,
                        color: palette.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 80),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryLine(
    String label,
    String val,
    AppPalette palette, {
    Color? color,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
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
          Text(
            val,
            style: AppFonts.body(
              fontSize: AppText.body,
              fontWeight: FontWeight.w600,
              color: color ?? palette.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
