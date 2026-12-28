import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garage_manager/data/api/model_json.dart';
import 'package:garage_manager/data/garage_profile.dart';
import 'package:garage_manager/data/mock/mock_garage_repository.dart';
import 'package:garage_manager/models/customer.dart';
import 'package:garage_manager/models/invoice.dart';
import 'package:garage_manager/models/maintenance_item.dart';
import 'package:garage_manager/models/payment.dart';
import 'package:garage_manager/providers/auth_provider.dart';
import 'package:garage_manager/providers/garage_provider.dart';
import 'package:garage_manager/screens/invoices/invoice_preview_screen.dart';
import 'package:garage_manager/screens/payments/payment_collection_screen.dart';
import 'package:garage_manager/theme/app_theme.dart';
import 'package:garage_manager/utils/bill_message.dart';
import 'package:garage_manager/utils/invoice_pdf.dart';
import 'package:garage_manager/utils/upi_link.dart';
import 'package:provider/provider.dart';

const _profile = GarageProfile(
  name: 'Sharma & Sons Motors',
  tagline: 'Multi-brand car service',
  addressLine: '12 MG Road',
  city: 'Pune 411001',
  phone: '9876543210',
  email: 'hello@example.com',
  gstin: '27ABCDE1234F1Z5',
  upiId: 'sharma@upi',
);

MaintenanceItem _item(int i, {double tax = 18, bool labour = false}) =>
    MaintenanceItem(
      id: '$i',
      name: labour ? 'Brake service labour' : 'Front brake pad set',
      category: labour ? ItemCategory.labour : ItemCategory.sparePart,
      unitPrice: 1200,
      quantity: labour ? 1 : 2,
      discountPercent: labour ? 0 : 10,
      taxPercent: tax,
      isLabour: labour,
    );

Invoice _invoice({
  String number = 'INV-2026-1001',
  List<MaintenanceItem>? items,
  List<Payment> payments = const [],
  DateTime? cancelledAt,
  String? terms,
}) => Invoice(
  id: 'i1',
  invoiceNumber: number,
  customerId: 'c1',
  vehicleId: 'v1',
  kmReading: 45210,
  perItemTax: true,
  items: items ?? [_item(1), _item(2, tax: 28), _item(3, labour: true)],
  payments: payments,
  invoiceDate: DateTime(2026, 12, 27),
  dueDate: DateTime(2027, 1, 3),
  cancelledAt: cancelledAt,
  notes: 'Next service at 50,000 km',
  termsAndConditions: terms,
);

/// Set PDF_OUT to a folder to keep the generated files for a look.
void _keep(String name, Uint8List pdf) {
  final out = Platform.environment['PDF_OUT'];
  if (out != null) File('$out/$name.pdf').writeAsBytesSync(pdf);
}

int _pages(Uint8List pdf) =>
    RegExp(r'/Type\s*/Page\b').allMatches(latin1.decode(pdf)).length;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('file name drops characters that are not allowed in file names', () {
    expect(invoicePdfFileName(_invoice()), 'INV-2026-1001.pdf');
    expect(invoicePdfFileName(_invoice(number: 'INV/26/1')), 'INV-26-1.pdf');
    expect(invoicePdfFileName(_invoice(number: '../..')), 'invoice.pdf');
  });

  test('UPI link asks for the exact balance, and only when one is owed', () {
    final invoice = _invoice();
    expect(
      upiPayLink(invoice, _profile),
      'upi://pay?pa=sharma@upi&pn=Sharma%20%26%20Sons%20Motors'
      '&am=${invoice.balanceDue.toStringAsFixed(2)}&cu=INR',
    );
    expect(
      upiPayLink(_invoice(cancelledAt: DateTime(2026, 12, 28)), _profile),
      isNull,
    );
  });

  group('billMessage', () {
    final rahul = Customer(id: 'c1', name: 'Rahul', phone: '9812345678');
    Payment pay(double amount, PaymentMode mode, [String? ref]) => Payment(
      id: 'p1',
      invoiceId: 'i1',
      amount: amount,
      mode: mode,
      paymentDate: DateTime(2026, 12, 27),
      transactionRef: ref,
    );

    test('links to the online invoice when the server has one', () {
      final json = {
        ...invoiceToJson(_invoice()),
        'shareToken': '7d3f6a2e-0000-4000-8000-000000000001',
      };
      // copyWith keeps the token, e.g. after a payment is recorded.
      final invoice = invoiceFromJson(json).copyWith(notes: 'x');
      const link =
          'https://garage.nexorytechnologies.com/bill/'
          '7d3f6a2e-0000-4000-8000-000000000001';
      expect(billLink(invoice), link);
      final text = billMessage(invoice: invoice, profile: _profile);
      expect(text, contains('\n\nView invoice online: $link\n\n'));
      expect(text, contains('To pay by UPI, open the link below, scan'));

      expect(billLink(_invoice()), isNull);
      expect(
        billMessage(invoice: _invoice(), profile: _profile),
        isNot(contains('View invoice online')),
      );
    });

    test('unpaid bill says thank you and how to pay', () {
      expect(
        billMessage(invoice: _invoice(), profile: _profile, customer: rahul),
        'Hello Rahul,\n\n'
        'Thank you for choosing Sharma & Sons Motors. '
        'Your tax invoice INV-2026-1001 is attached.\n\n'
        'Total: ₹6,729.60\n'
        'Balance due: ₹6,729.60\n'
        'Pay by: 03 Jan 2027\n\n'
        'To pay by UPI, scan the QR code in the PDF or use UPI ID: '
        'sharma@upi\n\n'
        'Sharma & Sons Motors',
      );
    });

    test('part payment receipt still shows what is owed', () {
      final p = pay(1500, PaymentMode.upi, 'UTR-1');
      final text = billMessage(
        invoice: _invoice(payments: [p]),
        profile: _profile,
        customer: rahul,
        received: p,
      );
      expect(
        text,
        contains(
          'We have received your payment of ₹1,500.00 by UPI (ref UTR-1). '
          'Thank you!',
        ),
      );
      expect(text, contains('Paid so far: ₹1,500.00\nBalance due: ₹5,229.60'));
      expect(text, contains('UPI ID: sharma@upi'));
    });

    test('settled bill no longer asks for money', () {
      final p = pay(6729.60, PaymentMode.cash);
      final text = billMessage(
        invoice: _invoice(payments: [p]),
        profile: _profile,
        received: p,
      );
      expect(text, startsWith('Hello,\n'));
      expect(text, contains('₹6,729.60 in cash. Thank you!'));
      expect(text, contains('Paid in full'));
      expect(text, isNot(contains('UPI')));
      expect(text, isNot(contains('Balance due')));
    });

    test('cancelled bill is not called paid', () {
      final text = billMessage(
        invoice: _invoice(cancelledAt: DateTime(2026, 12, 28)),
        profile: _profile,
      );
      expect(text, contains('has been cancelled'));
      expect(text, isNot(contains('Paid')));
      expect(text, isNot(contains('UPI')));
    });
  });

  group('buildInvoicePdf', () {
    Future<Uint8List> build(
      WidgetTester tester,
      String name,
      Invoice invoice, {
      String customer = 'Rahul Verma',
    }) async {
      // toImage() and asset loading need real async.
      final pdf = await tester.runAsync(
        () => buildInvoicePdf(
          invoice: invoice,
          profile: _profile,
          customer: Customer(id: 'c1', name: customer, phone: '9812345678'),
          jobCardNumber: 'JC-1002',
        ),
      );
      expect(latin1.decode(pdf!.sublist(0, 5)), '%PDF-');
      _keep(name, pdf);
      return pdf;
    }

    testWidgets('part-paid bill fits one page', (tester) async {
      final pdf = await build(
        tester,
        'partial',
        _invoice(
          payments: [
            Payment(
              id: 'p1',
              invoiceId: 'i1',
              amount: 1500,
              mode: PaymentMode.values.first,
              paymentDate: DateTime(2026, 12, 27),
              transactionRef: 'UTR-1',
            ),
          ],
        ),
      );
      expect(_pages(pdf), 1);
    });

    testWidgets('cancelled bill', (tester) async {
      await build(
        tester,
        'cancelled',
        _invoice(cancelledAt: DateTime(2026, 12, 28)),
      );
    });

    testWidgets('long bill with long terms runs over several pages', (
      tester,
    ) async {
      final pdf = await build(
        tester,
        'long',
        _invoice(
          items: [for (var i = 0; i < 60; i++) _item(i)],
          terms: List.filled(
            80,
            'Goods once sold will not be returned.',
          ).join('\n'),
        ),
      );
      expect(_pages(pdf), greaterThan(2));
    });

    testWidgets('one paragraph longer than a page', (tester) async {
      final pdf = await build(
        tester,
        'paragraph',
        _invoice(terms: 'Goods once sold will not be returned. ' * 250),
      );
      expect(_pages(pdf), greaterThan(1));
    });

    testWidgets('text Manrope cannot draw is placed as an image', (
      tester,
    ) async {
      final plain = await build(tester, 'latin', _invoice());
      final hindi = await build(
        tester,
        'hindi',
        _invoice(),
        customer: 'राहुल वर्मा',
      );
      expect(latin1.decode(plain), isNot(contains('/Subtype/Image')));
      expect(latin1.decode(hindi), contains('/Subtype/Image'));
    });
  });

  group('bill screen', () {
    Future<Invoice> pump(WidgetTester tester, {bool cancelled = false}) async {
      tester.view.physicalSize = const Size(430, 4000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final provider = GarageProvider(MockGarageRepository());
      await provider.load();
      final invoice = provider.invoices.firstWhere(
        (i) => i.payments.isEmpty && i.cancelledAt == null,
      );
      if (cancelled) await provider.cancelInvoice(invoice.id);
      await tester.pumpWidget(
        ChangeNotifierProvider<GarageProvider>.value(
          value: provider,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: InvoicePreviewScreen(invoiceId: invoice.id),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 2));
      return invoice;
    }

    testWidgets('WhatsApp on Android hands over the PDF and the number', (
      tester,
    ) async {
      final calls = <MethodCall>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('com.nexory.garage/whatsapp'),
        (call) async {
          calls.add(call);
          return true;
        },
      );
      final invoice = await pump(tester);
      await tester.tap(find.text('WhatsApp'));
      for (var i = 0; i < 40 && calls.isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
      }
      await tester.pump(const Duration(seconds: 1));

      expect(calls.single.method, 'sendPdf');
      final args = calls.single.arguments as Map;
      expect(args['fileName'], '${invoice.invoiceNumber}.pdf');
      expect(args['phone'], matches(RegExp(r'^91\d{10}$')));
      expect(args['message'], contains(invoice.invoiceNumber));
      expect(
        latin1.decode((args['bytes'] as Uint8List).sublist(0, 5)),
        '%PDF-',
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));

    testWidgets('receipt goes to WhatsApp right after a payment', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(430, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final calls = <MethodCall>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('com.nexory.garage/whatsapp'),
        (call) async {
          calls.add(call);
          return true;
        },
      );
      final provider = GarageProvider(MockGarageRepository());
      await provider.load();
      final invoice = provider.invoices.firstWhere(
        (i) => i.payments.isEmpty && i.cancelledAt == null,
      );
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<GarageProvider>.value(value: provider),
            ChangeNotifierProvider<AuthProvider>(create: (_) => AuthProvider()),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => PaymentCollectionScreen(invoice: invoice),
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Record payment'));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('Send receipt on WhatsApp'));
      for (var i = 0; i < 40 && calls.isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();

      final message = (calls.single.arguments as Map)['message'] as String;
      expect(message, contains('We have received your payment of'));
      expect(message, contains('Paid in full'));
      // Back where the payment was started from, with the sheet gone.
      expect(find.text('open'), findsOneWidget);
      expect(find.text('Payment received'), findsNothing);
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));

    testWidgets('cancelled bill can be downloaded but not sent', (
      tester,
    ) async {
      await pump(tester, cancelled: true);
      expect(find.text('Download PDF'), findsOneWidget);
      expect(find.text('WhatsApp'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
  });
}
