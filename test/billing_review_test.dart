import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garage_manager/data/api/model_json.dart';
import 'package:garage_manager/data/garage_profile.dart';
import 'package:garage_manager/data/mock/mock_garage_repository.dart';
import 'package:garage_manager/models/customer.dart';
import 'package:garage_manager/models/invoice.dart';
import 'package:garage_manager/models/maintenance_item.dart';
import 'package:garage_manager/models/quotation.dart';
import 'package:garage_manager/providers/garage_provider.dart';
import 'package:garage_manager/screens/invoices/invoice_preview_screen.dart';
import 'package:garage_manager/theme/app_theme.dart';
import 'package:garage_manager/utils/bill_message.dart';
import 'package:garage_manager/utils/bill_parties.dart';
import 'package:garage_manager/widgets/edit_item_dialog.dart';
import 'package:provider/provider.dart';

MaintenanceItem _item(
  String id,
  double price, {
  double quantity = 1,
  double rate = 18,
  double discount = 0,
}) => MaintenanceItem(
  id: id,
  name: id,
  category: ItemCategory.sparePart,
  unitPrice: price,
  quantity: quantity,
  taxPercent: rate,
  discountPercent: discount,
);

/// As the database keeps it: ten decimals.
MaintenanceItem _stored(MaintenanceItem i) => i.copyWith(
  discountPercent: double.parse(i.discountPercent.toStringAsFixed(10)),
);

(Quotation, Invoice) _convert(List<MaintenanceItem> items, double discount) => (
  Quotation(
    id: 'q', quotationNumber: 'EST', customerId: 'c', vehicleId: 'v',
    kmReading: 0, items: items, overallDiscount: discount,
    perItemTax: true, gstRules: 1,
  ),
  Invoice(
    id: 'i', invoiceNumber: 'INV', customerId: 'c', vehicleId: 'v',
    kmReading: 0, perItemTax: true, gstRules: 1,
    items: GarageProvider.itemsWithDocumentDiscount(items, discount)
        .map(_stored)
        .toList(),
  ),
);

const _today = GarageProfile(
  name: 'New Name', tagline: '', addressLine: '9 New Road', city: 'Pune',
  phone: '9876543210', email: '', gstin: '', upiId: 'new@upi',
);

void main() {
  test('estimate discount gives the approved total on the bill', () {
    for (final (price, discount, total) in [
      (27000.0, 1000.0, 30680.0),
      (61000.0, 2000.0, 69620.0),
      (145000.0, 5000.0, 165200.0),
    ]) {
      final (quote, bill) = _convert([_item('a', price)], discount);
      expect(quote.grandTotal, total);
      expect(bill.grandTotal, total);
    }
  });

  test('any estimate: same taxable amount, same total at one GST rate', () {
    final random = Random(1);
    var mixedOff = 0.0;
    for (var n = 0; n < 20000; n++) {
      final oneRate = n.isEven;
      final items = [
        for (var i = 0; i <= random.nextInt(8); i++)
          _item(
            '$i',
            (random.nextInt(5000000) + 1) / 100,
            quantity: (random.nextInt(500) + 1) / 100,
            rate: oneRate ? 18 : [0.0, 5.0, 18.0][random.nextInt(3)],
            discount: random.nextInt(4) == 0 ? 10 : 0,
          ),
      ];
      final gross = items.fold(0.0, (s, i) => s + i.taxableAmount);
      final discount = (gross * random.nextDouble() * 100).floor() / 100;
      final (quote, bill) = _convert(items, discount);
      expect(bill.taxableSubtotal, closeTo(quote.grandTotal - quote.totalTaxAmount, 1e-6));
      final off = (bill.grandTotal - quote.grandTotal).abs();
      if (oneRate) {
        expect(off, lessThan(1e-6), reason: '$n');
      } else {
        mixedOff = max(mixedOff, off);
      }
    }
    // With several rates the paise of each line decide the tax.
    expect(mixedOff, lessThan(0.0401));
    debugPrint('largest difference with mixed rates: $mixedOff');
  });

  test('a discount of everything, nothing, or on free lines', () {
    final items = [_item('a', 100), _item('b', 0), _item('c', 50, discount: 100)];
    List<double> percents(double d) => GarageProvider.itemsWithDocumentDiscount(
      items,
      d,
    ).map((i) => i.discountPercent).toList();
    expect(percents(0), [0, 0, 100]);
    expect(percents(25), [25, 0, 100]);
    expect(percents(100), [100, 0, 100]);
  });

  group('details on an issued bill', () {
    final sent = Invoice(
      id: 'i', invoiceNumber: 'INV-1', customerId: 'c', vehicleId: 'v',
      kmReading: 0, items: [_item('a', 100)], perItemTax: true, gstRules: 1,
      placeOfSupply: '27', invoiceDate: DateTime(2026, 12, 1),
    );
    Invoice received({String address = '1 Old Road'}) => invoiceFromJson({
      ...invoiceToJson(sent),
      'seller': {
        'name': 'Pune Motors', 'addressLine': address, 'city': '',
        'gstin': '27ABCDE1234F1Z5', 'compositionScheme': false,
      },
      'buyer': {'name': 'Asha', 'address': '', 'gstin': '27AAAAA0000A1Z5'},
    });
    final customer = Customer(
      id: 'c', name: 'Asha New', phone: '9812345678',
      address: 'Lane 5', gstin: '29AAAAA0000A1Z3',
    );

    test('stay as issued, contact and payment details follow today', () {
      final bill = received().copyWith(notes: 'x'); // survives copyWith
      final seller = sellerOnBill(bill, _today);
      expect(
        [seller.name, seller.gstin, seller.addressLine, seller.city],
        ['Pune Motors', '27ABCDE1234F1Z5', '1 Old Road', ''],
      );
      expect([seller.phone, seller.upiId], ['9876543210', 'new@upi']);
      final buyer = buyerOnBill(bill, customer)!;
      expect(
        [buyer.name, buyer.gstin, buyer.address, buyer.phone],
        ['Asha', '27AAAAA0000A1Z5', 'Lane 5', '9812345678'],
      );
      expect(sellerOnBill(received(address: ''), _today).city, 'Pune');
      expect(
        billMessage(invoice: bill, profile: _today),
        contains('Your tax invoice INV-1'),
      );
    });

    testWidgets('are what the bill screen shows', (tester) async {
      final repo = MockGarageRepository();
      await repo.createInvoice(received());
      final provider = GarageProvider(repo);
      await provider.load();
      await tester.pumpWidget(
        ChangeNotifierProvider<GarageProvider>.value(
          value: provider,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const InvoicePreviewScreen(invoiceId: 'i'),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 2));
      for (final text in [
        'Tax invoice', 'Pune Motors', 'GSTIN 27ABCDE1234F1Z5', '1 Old Road',
        'Asha', 'GSTIN: 27AAAAA0000A1Z5',
      ]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });

    test('older servers send none: today is used', () {
      final bill = invoiceFromJson(invoiceToJson(sent));
      expect(sellerOnBill(bill, _today), same(_today));
      expect(buyerOnBill(bill, customer), same(customer));
    });
  });

  testWidgets('editing a line keeps an exact discount', (tester) async {
    final item = _item('Part', 27000, discount: 3.7037037037);
    MaintenanceItem? result;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async =>
                result = await showEditItemDialog(context, item),
            child: const Text('open'),
          ),
        ),
      ),
    );
    Future<void> edit([String? discount]) async {
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('3.7'), findsOneWidget);
      if (discount != null) {
        await tester.enterText(find.text('3.7'), discount);
      }
      await tester.tap(find.text('Update item'));
      await tester.pumpAndSettle();
    }

    await edit();
    expect(result!.discountPercent, 3.7037037037);
    await edit('5');
    expect(result!.discountPercent, 5);
  });
}
