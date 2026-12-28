import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart' as painting;
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../data/garage_profile.dart';
import '../models/customer.dart';
import '../models/invoice.dart';
import '../models/maintenance_item.dart';
import '../models/vehicle.dart';
import '../theme/app_fonts.dart';
import 'bill_parties.dart';
import 'currency_formatter.dart';
import 'date_formatter.dart';
import 'grouped_number.dart';
import 'gst_rules.dart';
import 'payment_mode_display.dart';
import 'phone_format.dart';
import 'quantity_formatter.dart';
import 'upi_link.dart';

/// File name for a bill's PDF, e.g. "INV-2026-1001.pdf". Bill numbers can hold
/// characters that are not allowed in file names ("INV/26/1").
String invoicePdfFileName(Invoice invoice) {
  final safe = invoice.invoiceNumber
      .replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '-')
      .replaceAll(RegExp(r'^[-.]+|[-.]+$'), '');
  return '${safe.isEmpty ? 'invoice' : safe}.pdf';
}

/// Builds the A4 PDF of [invoice]. Same content and the same money getters as
/// InvoicePreviewScreen, so the file always matches the bill on screen.
Future<Uint8List> buildInvoicePdf({
  required Invoice invoice,
  required GarageProfile profile,
  Customer? customer,
  Vehicle? vehicle,
  String? jobCardNumber,
}) async {
  final text = _PdfText(
    regular: await rootBundle.load('assets/google_fonts/Manrope-Regular.ttf'),
    bold: await rootBundle.load('assets/google_fonts/Manrope-Bold.ttf'),
  );
  final cancelled = invoice.status == InvoiceStatus.cancelled;
  final seller = sellerOnBill(invoice, profile);
  customer = buyerOnBill(invoice, customer);
  final docType = billDocType(
    seller,
    taxed: invoice.taxBreakdown.isNotEmpty,
  );

  // Everything is laid out before the page is built because text() may need
  // to paint a string first, which is asynchronous.
  final header = await _header(
    text,
    invoice,
    seller,
    docType: docType,
    jobCardNumber: jobCardNumber,
  );
  final parties = await _parties(text, invoice, customer, vehicle);
  final items = await _items(text, invoice);
  final summary = await _summary(text, invoice, profile);
  final payments = await _payments(text, invoice);
  final place = stateLabel(invoice.placeOfSupply);
  final footnotes = [
    if (docType == 'Bill of supply')
      ...await _footnote(text, 'GST', compositionNote),
    if (place != null)
      ...await _footnote(text, 'Tax payable on reverse charge', 'No'),
    ...await _footnote(text, 'Notes', invoice.notes),
    ...await _footnote(text, 'Terms & Conditions', invoice.termsAndConditions),
  ];

  final signature = seller.gstin.trim().isEmpty
      ? null
      : await _signature(text, seller);

  final doc = pw.Document(
    title: '$docType ${invoice.invoiceNumber}',
    author: seller.name,
  );
  doc.addPage(
    pw.MultiPage(
      pageTheme: pw.PageTheme(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(_margin),
        theme: pw.ThemeData.withFont(base: text.regular, bold: text.bold),
        buildBackground: cancelled
            ? (_) => pw.FullPage(
                ignoreMargins: true,
                child: pw.Watermark.text(
                  'CANCELLED',
                  style: pw.TextStyle(
                    color: PdfColors.red100,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              )
            : null,
      ),
      footer: (context) => pw.Container(
        alignment: pw.Alignment.centerRight,
        margin: const pw.EdgeInsets.only(top: 10),
        child: pw.Text(
          '${invoice.invoiceNumber}  ·  '
          'Page ${context.pageNumber} of ${context.pagesCount}',
          style: const pw.TextStyle(fontSize: 8, color: _muted),
        ),
      ),
      build: (_) => [
        header,
        _rule(top: 14, bottom: 12),
        parties,
        pw.SizedBox(height: 16),
        items,
        pw.SizedBox(height: 12),
        summary,
        ...payments,
        ...footnotes,
        ?signature,
      ],
    ),
  );
  return doc.save();
}

const double _margin = 36;
final double _contentWidth = PdfPageFormat.a4.width - 2 * _margin;

const _ink = PdfColor.fromInt(0xFF1A1A1A);
const _muted = PdfColor.fromInt(0xFF6B6B6B);
const _line = PdfColor.fromInt(0xFFDDDDDD);
const _shade = PdfColor.fromInt(0xFFF2F2F2);
const _paid = PdfColor.fromInt(0xFF0B8A4B);
const _due = PdfColor.fromInt(0xFFB45309);

pw.Widget _rule({double top = 0, double bottom = 0}) => pw.Container(
  margin: pw.EdgeInsets.only(top: top, bottom: bottom),
  height: 0.8,
  color: _line,
);

Future<pw.Widget> _header(
  _PdfText text,
  Invoice invoice,
  GarageProfile profile, {
  required String docType,
  String? jobCardNumber,
}) async {
  const sellerWidth = 300.0;
  final address = [
    profile.addressLine,
    profile.city,
  ].where((e) => e.trim().isNotEmpty).join(', ');
  return pw.Row(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
    children: [
      pw.SizedBox(
        width: sellerWidth,
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            await text(profile.name, size: 17, bold: true, width: sellerWidth),
            pw.SizedBox(height: 3),
            for (final line in [
              profile.tagline,
              address,
              if (profile.phone.trim().isNotEmpty)
                'Ph ${formatPhone(profile.phone)}',
              profile.email,
            ])
              if (line.trim().isNotEmpty)
                await text(line, size: 9, color: _muted, width: sellerWidth),
            if (profile.gstin.trim().isNotEmpty)
              await text('GSTIN ${profile.gstin}', size: 9, bold: true),
          ],
        ),
      ),
      pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.end,
        children: [
          await text(docType, size: 10, color: _muted),
          await text(invoice.invoiceNumber, size: 14, bold: true),
          pw.SizedBox(height: 5),
          await text(
            'Date  ${AppDateFormatter.formatDate(invoice.invoiceDate)}',
            size: 9,
          ),
          // Settled bills don't need a pay-by date.
          if (invoice.dueDate != null && invoice.balanceDue > 0)
            await text(
              'Pay by  ${AppDateFormatter.formatDate(invoice.dueDate!)}',
              size: 9,
            ),
          if (jobCardNumber != null)
            await text('Job card  $jobCardNumber', size: 9),
        ],
      ),
    ],
  );
}

Future<pw.Widget> _parties(
  _PdfText text,
  Invoice invoice,
  Customer? customer,
  Vehicle? vehicle,
) async {
  final width = _contentWidth / 2 - 10;
  final address = customer?.address?.trim() ?? '';
  final gstin = customer?.gstin?.trim() ?? '';
  return pw.Row(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
    children: [
      pw.SizedBox(
        width: width,
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            await text('Billed to', size: 9, color: _muted),
            await text(customer?.name ?? '-', size: 12, bold: true, width: width),
            if (customer != null && customer.phone.trim().isNotEmpty)
              await text(formatPhone(customer.phone), size: 9),
            if (address.isNotEmpty)
              await text(address, size: 9, color: _muted, width: width),
            if (gstin.isNotEmpty)
              await text('GSTIN $gstin', size: 9, bold: true),
            if (stateLabel(invoice.placeOfSupply) case final place?)
              await text('Place of supply: $place', size: 9, width: width),
          ],
        ),
      ),
      pw.SizedBox(
        width: width,
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            await text('Vehicle', size: 9, color: _muted),
            await text(
              vehicle?.registrationNumber ?? '-',
              size: 12,
              bold: true,
              width: width,
            ),
            if (vehicle != null)
              await text(vehicle.displayName, size: 9, width: width),
            await text(
              '${groupDigits(invoice.kmReading)} km',
              size: 9,
              color: _muted,
            ),
          ],
        ),
      ),
    ],
  );
}

String _percent(double rate) => rate == rate.roundToDouble()
    ? '${rate.toStringAsFixed(0)}%'
    : '${rate.toStringAsFixed(1)}%';

Future<pw.Widget> _items(_PdfText text, Invoice invoice) async {
  // The screen has no room for the rate per line; on paper it shows which
  // lines each CGST/SGST total comes from.
  final showTax = invoice.taxBreakdown.isNotEmpty;
  final widths = <double>[_contentWidth - (showTax ? 260 : 215), 45, 80];
  if (showTax) widths.add(45);
  widths.add(90);
  const pad = pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6);

  Future<pw.Widget> cell(
    String value, {
    bool bold = false,
    bool head = false,
    bool left = false,
  }) async => pw.Container(
    padding: pad,
    alignment: left ? pw.Alignment.centerLeft : pw.Alignment.centerRight,
    child: await text(
      value,
      size: head ? 9 : 10,
      bold: bold || head,
      color: head ? _muted : _ink,
    ),
  );

  Future<pw.Widget> description(int number, MaintenanceItem item) async {
    final width = widths.first - 12;
    return pw.Container(
      padding: pad,
      alignment: pw.Alignment.centerLeft,
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          await text('$number. ${item.name}', size: 10, bold: true, width: width),
          await text(
            [
              item.isLabour
                  ? 'Labour Charge'
                  : 'Part • ${item.category.displayName}',
              ?item.hsnLabel,
              ?item.discountLabel,
            ].join(' • '),
            size: 8,
            color: _muted,
          ),
        ],
      ),
    );
  }

  return pw.Table(
    columnWidths: {
      for (final (i, width) in widths.indexed) i: pw.FixedColumnWidth(width),
    },
    defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
    border: const pw.TableBorder(
      horizontalInside: pw.BorderSide(color: _line, width: 0.6),
      bottom: pw.BorderSide(color: _line, width: 0.6),
    ),
    children: [
      pw.TableRow(
        repeat: true, // on every page of a long bill
        decoration: const pw.BoxDecoration(color: _shade),
        children: [
          await cell('Item', head: true, left: true),
          await cell('Qty', head: true),
          await cell('Rate', head: true),
          if (showTax) await cell('GST', head: true),
          await cell('Amount', head: true),
        ],
      ),
      for (final (i, item) in invoice.items.indexed)
        pw.TableRow(
          children: [
            await description(i + 1, item),
            await cell(formatQuantity(item.quantity)),
            await cell(CurrencyFormatter.formatBill(item.unitPrice)),
            if (showTax)
              await cell(
                _percent(
                  invoice.perItemTax ? item.taxPercent : invoice.taxPercent,
                ),
              ),
            await cell(
              CurrencyFormatter.formatBill(item.taxableAmount),
              bold: true,
            ),
          ],
        ),
    ],
  );
}

/// Totals on the right, and the UPI QR beside them while money is owed.
Future<pw.Widget> _summary(
  _PdfText text,
  Invoice invoice,
  GarageProfile profile,
) async {
  Future<pw.Widget> row(
    String label,
    double amount, {
    String prefix = '',
    double size = 10,
    bool bold = false,
    PdfColor color = _ink,
  }) async => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    child: pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        await text(label, size: size, bold: bold, color: color),
        await text(
          '$prefix${CurrencyFormatter.formatBill(amount)}',
          size: size,
          bold: bold,
          color: color,
        ),
      ],
    ),
  );

  const qrTextWidth = 140.0;
  final payLink = upiPayLink(invoice, profile);
  return pw.Row(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
    children: [
      if (payLink == null)
        pw.SizedBox()
      else
        pw.Row(
          children: [
            pw.BarcodeWidget(
              barcode: pw.Barcode.qrCode(),
              data: payLink,
              width: 92,
              height: 92,
            ),
            pw.SizedBox(width: 12),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                await text(
                  'Scan to pay ${CurrencyFormatter.formatBill(invoice.balanceDue)}',
                  size: 10,
                  bold: true,
                  width: qrTextWidth,
                ),
                await text(
                  'UPI · ${profile.upiId.trim()}',
                  size: 8,
                  color: _muted,
                  width: qrTextWidth,
                ),
              ],
            ),
          ],
        ),
      pw.SizedBox(
        width: 230,
        child: pw.Column(
          children: [
            await row('Parts', invoice.partsSubtotal),
            await row('Labour', invoice.labourSubtotal),
            if (invoice.discountAmount > 0)
              await row(
                'Discount applied',
                invoice.discountAmount,
                prefix: '- ',
                color: _paid,
              ),
            if (invoice.taxLines.isNotEmpty)
              await row('Taxable value', invoice.taxableSubtotal),
            for (final line in invoice.taxLines)
              await row(line.label, line.amount),
            _rule(top: 4, bottom: 4),
            await row('Total', invoice.grandTotal, size: 14, bold: true),
            await row(
              'Paid',
              invoice.totalPaidAmount,
              bold: true,
              color: _paid,
            ),
            await row(
              'Balance due',
              invoice.balanceDue,
              bold: true,
              color: invoice.balanceDue > 0 ? _due : _paid,
            ),
          ],
        ),
      ),
    ],
  );
}

/// Space to sign a printed copy.
Future<pw.Widget> _signature(_PdfText text, GarageProfile profile) async =>
    pw.Container(
      margin: const pw.EdgeInsets.only(top: 24),
      alignment: pw.Alignment.centerRight,
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.end,
        children: [
          await text('For ${profile.name}', size: 9, bold: true, width: 230),
          pw.SizedBox(height: 34),
          await text('Authorised signatory', size: 8, color: _muted),
        ],
      ),
    );

Future<List<pw.Widget>> _payments(_PdfText text, Invoice invoice) async {
  if (invoice.payments.isEmpty) return const [];
  final width = _contentWidth - 110;
  return [
    pw.SizedBox(height: 16),
    await text('Payment history', size: 10, bold: true),
    for (final p in invoice.payments)
      pw.Padding(
        padding: const pw.EdgeInsets.only(top: 4),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.SizedBox(
              width: width,
              child: await text(
                [
                  p.mode.label,
                  AppDateFormatter.formatDate(p.paymentDate),
                  if (p.transactionRef?.trim().isNotEmpty ?? false)
                    'ref ${p.transactionRef!.trim()}',
                  if (p.receivedBy?.trim().isNotEmpty ?? false)
                    'by ${p.receivedBy!.trim()}',
                ].join(' • '),
                size: 9,
                width: width,
              ),
            ),
            await text(
              CurrencyFormatter.formatBill(p.amount),
              size: 9,
              bold: true,
              color: _paid,
            ),
          ],
        ),
      ),
  ];
}

Future<List<pw.Widget>> _footnote(
  _PdfText text,
  String title,
  String? body,
) async {
  final value = body?.trim() ?? '';
  if (value.isEmpty) return const [];
  return [
    pw.SizedBox(height: 14),
    await text(title, size: 10, bold: true),
    pw.SizedBox(height: 2),
    // One widget per line so long terms can break across pages.
    for (final line in value.split('\n'))
      if (line.trim().isNotEmpty)
        await text(line.trimRight(), size: 9, color: _muted),
  ];
}

/// Text for the PDF. Manrope covers Latin text and ₹ but not Devanagari,
/// Gujarati, Tamil and so on, and the pdf package cannot shape those scripts
/// with any font. Such strings are painted by Flutter, which can, and placed
/// as a high-resolution image; everything else stays real, selectable text.
class _PdfText {
  _PdfText({required ByteData regular, required ByteData bold})
    : regular = pw.Font.ttf(regular),
      bold = pw.Font.ttf(bold),
      _glyphs = TtfParser(regular).charToGlyphIndexMap;

  final pw.Font regular;
  final pw.Font bold;
  final Map<int, int> _glyphs;

  /// Pixels per PDF point for painted text: 4 × 72 = 288 dpi.
  static const double _imageScale = 4;

  Future<pw.Widget> call(
    String value, {
    required double size,
    bool bold = false,
    PdfColor color = _ink,
    double? width,
  }) async {
    final drawable = value.runes.every(
      (rune) => rune == 0x0A || _glyphs.containsKey(rune),
    );
    if (drawable) {
      return pw.Text(
        value,
        overflow: pw.TextOverflow.span,
        style: pw.TextStyle(
          fontSize: size,
          color: color,
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
        ),
      );
    }
    return _painted(value, size, bold, color, width ?? _contentWidth);
  }

  Future<pw.Widget> _painted(
    String value,
    double size,
    bool bold,
    PdfColor color,
    double maxWidth,
  ) async {
    final painter = painting.TextPainter(
      text: painting.TextSpan(
        text: value,
        style: AppFonts.body(
          fontSize: size,
          fontWeight: bold ? ui.FontWeight.w700 : ui.FontWeight.w400,
          color: ui.Color(color.toInt()),
        ),
      ),
      textDirection: ui.TextDirection.ltr,
    )..layout(maxWidth: maxWidth);
    final recorder = ui.PictureRecorder();
    painter.paint(ui.Canvas(recorder)..scale(_imageScale), ui.Offset.zero);
    final picture = recorder.endRecording();
    final image = await picture.toImage(
      math.max(1, (painter.width * _imageScale).ceil()),
      math.max(1, (painter.height * _imageScale).ceil()),
    );
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    final widget = pw.Image(
      pw.MemoryImage(png!.buffer.asUint8List()),
      width: painter.width,
      height: painter.height,
    );
    image.dispose();
    picture.dispose();
    painter.dispose();
    return widget;
  }
}
