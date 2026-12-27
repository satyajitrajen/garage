import 'package:flutter/material.dart';
import 'package:garage_manager/theme/app_fonts.dart';
import 'package:provider/provider.dart';
import '../../widgets/form_surfaces.dart';
import '../../models/invoice.dart';
import '../../models/payment.dart';
import '../../providers/auth_provider.dart';
import '../../providers/garage_provider.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_palette.dart';
import '../../utils/app_snack_bar.dart';
import '../../utils/currency_formatter.dart';
import '../../utils/payment_mode_display.dart';
import '../../utils/send_bill.dart';
import '../../widgets/whatsapp_icon.dart';
import '../../theme/app_text.dart';
import '../../utils/error_message.dart';

class PaymentCollectionScreen extends StatefulWidget {
  final Invoice invoice;

  const PaymentCollectionScreen({super.key, required this.invoice});

  @override
  State<PaymentCollectionScreen> createState() =>
      _PaymentCollectionScreenState();
}

class _PaymentCollectionScreenState extends State<PaymentCollectionScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _refController = TextEditingController();
  final _notesController = TextEditingController();

  PaymentMode _selectedMode = PaymentMode.upi;
  bool _isFullPayment = true;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _amountController.text = widget.invoice.balanceDue.toStringAsFixed(2);
  }

  @override
  void dispose() {
    _amountController.dispose();
    _refController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _onPaymentTypeToggle(bool isFull) {
    setState(() {
      _isFullPayment = isFull;
      if (isFull) {
        _amountController.text = widget.invoice.balanceDue.toStringAsFixed(2);
      } else {
        _amountController.text = (widget.invoice.balanceDue / 2)
            .toStringAsFixed(2);
      }
    });
  }

  double _remainingDueSnapshot = 0;

  Future<void> _submitPayment() async {
    // Latch: a fast double-tap on Confirm must not record the payment twice —
    // both taps would pass the balance check before the first save lands.
    if (_isSaving) return;
    if (!_formKey.currentState!.validate()) return;

    final provider = Provider.of<GarageProvider>(context, listen: false);
    // Always validate against the live invoice, not the snapshot passed to
    // this screen — the invoice may have changed since we were pushed.
    final invoice =
        provider.getInvoiceById(widget.invoice.id) ?? widget.invoice;

    final amount = double.tryParse(_amountController.text.trim()) ?? 0.0;
    if (amount <= 0) {
      showAppSnackBar(
        context,
        'Payment amount must be greater than zero',
        type: SnackBarType.error,
      );
      return;
    }

    if (amount > invoice.balanceDue + 0.01) {
      showAppSnackBar(
        context,
        'Amount cannot exceed pending balance of ${CurrencyFormatter.format(invoice.balanceDue)}',
        type: SnackBarType.error,
      );
      return;
    }

    setState(() => _isSaving = true);

    final Payment payment;
    try {
      payment = await provider.recordPayment(
        invoiceId: invoice.id,
        amount: amount,
        mode: _selectedMode,
        transactionRef: _refController.text.trim().isEmpty
            ? null
            : _refController.text.trim(),
        notes: _notesController.text.trim().isEmpty
            ? null
            : _notesController.text.trim(),
        // Credit the person actually signed in; the settings default
        // ("Cashier") is only a fallback for nameless accounts.
        receivedBy: _receiverName(),
      );
    } catch (e) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        'Could not record payment: ${errorMessage(e)}',
        type: SnackBarType.error,
      );
      return;
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }

    // Show confirmation modal / dialog
    _remainingDueSnapshot = (invoice.balanceDue - payment.amount).clamp(
      0,
      double.infinity,
    );
    _showReceiptSuccessDialog(payment, invoice.invoiceNumber);
  }

  /// Sends the updated bill, then goes back to it like Done does. The sheet is
  /// closed first because it would cover any message shown meanwhile.
  Future<void> _sendReceipt(Payment payment, {required bool onWhatsApp}) async {
    final invoice = context.read<GarageProvider>().getInvoiceById(
      widget.invoice.id,
    );
    setState(() => _isSaving = true);
    try {
      if (invoice != null) {
        await sendBill(
          context,
          onWhatsApp ? BillAction.whatsapp : BillAction.share,
          invoice,
          received: payment,
        );
      }
    } finally {
      if (mounted) Navigator.pop(context, true);
    }
  }

  void _showReceiptSuccessDialog(Payment payment, String invoiceNumber) {
    final customer = context.read<GarageProvider>().getCustomerById(
      widget.invoice.customerId,
    );
    final hasWhatsApp = customer?.effectiveWhatsApp.trim().isNotEmpty ?? false;
    // Bottom sheet receipt (was a centred popup). Not dismissible by drag
    // or tap-outside: Done also returns to the bill.
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isDismissible: false,
      enableDrag: false,
      isScrollControlled: true,
      builder: (sheetContext) {
        final palette = sheetContext.palette;
        Widget row(String label, String value, {Color? color}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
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
              Text(
                value,
                style: AppFonts.body(
                  fontSize: AppText.body,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ],
          ),
        );
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: palette.badgeGreenBg,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.check_circle_rounded,
                      color: palette.paid,
                      size: 44,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Payment received',
                  textAlign: TextAlign.center,
                  style: AppFonts.display(
                    fontSize: AppText.headline,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      CurrencyFormatter.formatExact(payment.amount),
                      style: AppFonts.figure(fontSize: 30, color: palette.paid),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: palette.cardAlt,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    children: [
                      row('Bill', invoiceNumber),
                      row('Paid via', payment.mode.label),
                      if (payment.transactionRef != null)
                        row('Reference', payment.transactionRef!),
                      row(
                        'Remaining due',
                        CurrencyFormatter.formatExact(_remainingDueSnapshot),
                        color: _remainingDueSnapshot > 0
                            ? palette.pending
                            : palette.paid,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(sheetContext);
                    _sendReceipt(payment, onWhatsApp: hasWhatsApp);
                  },
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    foregroundColor: hasWhatsApp ? whatsAppGreenDark : null,
                    side: hasWhatsApp
                        ? const BorderSide(color: whatsAppGreen)
                        : null,
                  ),
                  icon: hasWhatsApp
                      ? const WhatsAppIcon(size: 18)
                      : const Icon(Icons.ios_share_rounded, size: 18),
                  label: Text(
                    hasWhatsApp ? 'Send receipt on WhatsApp' : 'Share receipt',
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(height: 10),
                FormPrimaryButton(
                  label: 'Done',
                  onPressed: () {
                    Navigator.pop(sheetContext); // Close the sheet
                    Navigator.pop(context, true); // Back to the bill
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  String? _receiverName() {
    final name = context.read<AuthProvider>().user?.name.trim() ?? '';
    return name.isEmpty ? null : name;
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<GarageProvider>(context);
    final invoice =
        provider.getInvoiceById(widget.invoice.id) ?? widget.invoice;
    final customer = provider.getCustomerById(invoice.customerId);
    final vehicle = provider.getVehicleById(invoice.vehicleId);
    final palette = context.palette;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Record payment',
          style: AppFonts.body(fontWeight: FontWeight.w700),
        ),
      ),
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Pending Balance Card
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  // Palette card in both themes (design-system convention:
                  // flat, bordered cards instead of per-screen gradients).
                  color: palette.card,
                  border: Border.all(color: palette.border),
                  borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          invoice.invoiceNumber,
                          style: AppFonts.body(
                            color: palette.textPrimary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${vehicle?.registrationNumber ?? ""} • ${customer?.name ?? ""}',
                            style: AppFonts.body(
                              color: palette.textSecondary,
                              fontSize: AppText.caption,
                            ),
                            textAlign: TextAlign.end,
                            overflow: TextOverflow.ellipsis,
                            maxLines: 1,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Outstanding Balance Due',
                      style: AppFonts.body(
                        color: palette.textSecondary,
                        fontSize: AppText.caption,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      CurrencyFormatter.format(invoice.balanceDue),
                      style: AppFonts.body(
                        fontSize: AppText.display,
                        fontWeight: FontWeight.w700,
                        color: palette.textPrimary,
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 12,
                      runSpacing: 4,
                      children: [
                        Text(
                          'Total Bill: ${CurrencyFormatter.format(invoice.grandTotal)}',
                          style: AppFonts.body(
                            color: palette.textSecondary,
                            fontSize: AppText.label,
                          ),
                        ),
                        Text(
                          'Paid So Far: ${CurrencyFormatter.format(invoice.totalPaidAmount)}',
                          style: AppFonts.body(
                            color: palette.textPrimary,
                            fontSize: AppText.label,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // Full vs Partial Payment Choice
              Text(
                'Payment Type',
                style: AppFonts.body(
                  fontSize: AppText.subtitle,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _onPaymentTypeToggle(true),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: _isFullPayment
                            ? palette.primary.withOpacity(0.12)
                            : Colors.transparent,
                        side: BorderSide(
                          color: _isFullPayment
                              ? palette.primary
                              : palette.textMuted,
                          width: _isFullPayment ? 2 : 1,
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      child: Text(
                        'Full Payment (${CurrencyFormatter.format(invoice.balanceDue)})',
                        style: AppFonts.body(
                          fontWeight: _isFullPayment
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: _isFullPayment
                              ? palette.primary
                              : palette.textPrimary,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _onPaymentTypeToggle(false),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: !_isFullPayment
                            ? palette.primary.withOpacity(0.12)
                            : Colors.transparent,
                        side: BorderSide(
                          color: !_isFullPayment
                              ? palette.primary
                              : palette.textMuted,
                          width: !_isFullPayment ? 2 : 1,
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      child: Text(
                        'Partial Payment',
                        style: AppFonts.body(
                          fontWeight: !_isFullPayment
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: !_isFullPayment
                              ? palette.primary
                              : palette.textPrimary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Amount Field
              TextFormField(
                controller: _amountController,
                keyboardType: TextInputType.number,
                style: AppFonts.body(
                  fontSize: AppText.headline,
                  fontWeight: FontWeight.w700,
                ),
                decoration: InputDecoration(
                  labelText: 'Amount Received (₹) *',
                  prefixIcon: Icon(
                    Icons.currency_rupee_rounded,
                    color: palette.primary,
                  ),
                ),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) return 'Enter amount';
                  final num = double.tryParse(val.trim());
                  if (num == null || num <= 0) return 'Invalid amount';
                  return null;
                },
              ),
              const SizedBox(height: 20),

              // Payment Mode Selector
              Text(
                'Payment Mode',
                style: AppFonts.body(
                  fontSize: AppText.subtitle,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: PaymentMode.values.map((mode) {
                  final isSelected = _selectedMode == mode;
                  return ChoiceChip(
                    label: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          mode.icon,
                          size: 16,
                          color: isSelected
                              ? palette.onPrimary
                              : palette.primary,
                        ),
                        const SizedBox(width: 6),
                        Text(mode.label),
                      ],
                    ),
                    selected: isSelected,
                    selectedColor: palette.primary,
                    labelStyle: TextStyle(
                      color: isSelected
                          ? palette.onPrimary
                          : palette.textPrimary,
                      fontWeight: isSelected
                          ? FontWeight.w700
                          : FontWeight.w500,
                    ),
                    onSelected: (selected) {
                      if (selected) setState(() => _selectedMode = mode);
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 20),

              // Transaction Reference (if UPI / Card / Bank / Cheque)
              TextFormField(
                controller: _refController,
                decoration: InputDecoration(
                  labelText: _selectedMode == PaymentMode.cash
                      ? 'Cash Receipt / Handover Note (Optional)'
                      : _selectedMode == PaymentMode.upi
                      ? 'UPI Reference / UTR Number'
                      : _selectedMode == PaymentMode.card
                      ? 'POS Approval / Last 4 Digits'
                      : 'Bank UTR / Cheque Number',
                  prefixIcon: const Icon(Icons.pin_outlined),
                ),
              ),
              const SizedBox(height: 14),

              // Notes
              TextFormField(
                controller: _notesController,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Payment Notes / Receiver Remarks',
                  hintText:
                      'e.g. Received full settlement in cash with receipt issued',
                  prefixIcon: Icon(Icons.note_alt_outlined),
                ),
              ),
              const SizedBox(height: 32),

              // Submit Button
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _isSaving ? null : _submitPayment,
                  icon: _isSaving
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.verified_rounded),
                  label: const Text('Record payment'),
                  // Brand red like every other main action.
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    backgroundColor: palette.primary,
                    foregroundColor: palette.onPrimary,
                  ),
                ),
              ),
              const SizedBox(height: 80),
            ],
          ),
        ),
      ),
    );
  }
}
