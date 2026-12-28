import 'dart:convert';
import 'dart:io';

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
import 'package:garage_manager/screens/customers/add_customer_screen.dart';
import 'package:garage_manager/theme/app_theme.dart';
import 'package:garage_manager/utils/bill_message.dart';
import 'package:garage_manager/utils/gst_rules.dart';
import 'package:garage_manager/utils/invoice_pdf.dart';
import 'package:garage_manager/widgets/edit_item_dialog.dart';
import 'package:provider/provider.dart';

GarageProfile _garage({
  String gstin = '27ABCDE1234F1Z5',
  bool composition = false,
}) => GarageProfile(
  name: 'Pune Motors',
  tagline: '',
  addressLine: '',
  city: '',
  phone: '',
  email: '',
  gstin: gstin,
  upiId: '',
  compositionScheme: composition,
);

Customer _customer({String? gstin, String? state}) =>
    Customer(id: 'c', name: 'C', phone: '1', gstin: gstin, stateCode: state);

MaintenanceItem _line(
  double price, {
  double tax = 18,
  double qty = 1,
  double discount = 0,
  bool labour = false,
  String? hsn,
}) => MaintenanceItem(
  id: '$price',
  name: labour ? 'Labour' : 'Wiper',
  category: labour ? ItemCategory.labour : ItemCategory.sparePart,
  unitPrice: price,
  quantity: qty,
  discountPercent: discount,
  taxPercent: tax,
  isLabour: labour,
  hsnCode: hsn,
);

Invoice _bill(
  List<MaintenanceItem> items, {
  double discount = 0,
  bool inter = false,
  String place = '27',
  int rules = currentGstRules,
}) => Invoice(
  id: 'i',
  invoiceNumber: 'INV-1',
  customerId: 'c',
  vehicleId: 'v',
  kmReading: 0,
  items: items,
  discountAmount: discount,
  perItemTax: true,
  gstRules: rules,
  interState: inter,
  placeOfSupply: place,
);

void main() {
  final backend = File('backend/internal/models/gst.go').readAsStringSync();

  test('matches the cases the backend is tested with, to the paisa', () {
    final cases =
        jsonDecode(
              File(
                'backend/internal/models/testdata/gst_cases.json',
              ).readAsStringSync(),
            )
            as List;
    expect(cases.length, greaterThan(300));
    for (final (i, c) in cases.indexed) {
      final bill = _bill(
        [
          for (final [p, q, d, t] in c['items'] as List)
            _line(
              (p as num).toDouble(),
              qty: (q as num).toDouble(),
              discount: (d as num).toDouble(),
              tax: (t as num).toDouble(),
            ),
        ],
        discount: (c['discount'] as num).toDouble(),
        inter: c['interState'] as bool,
      );
      expect(
        [
          for (final l in bill.taxLines) [l.name, l.rate, l.paise],
        ],
        c['taxLines'],
        reason: 'case $i',
      );
      expect((bill.grandTotal * 100).round(), c['totalPaise'], reason: '$i');
      // What is printed adds up exactly.
      expect(
        toPaise(bill.taxableSubtotal) +
            bill.taxLines.fold(0, (s, l) => s + l.paise),
        c['totalPaise'],
        reason: 'case $i',
      );
    }
  });

  test('state list and formats equal the backend', () {
    final states = {
      for (final m in RegExp(
        r'"(\d\d)": "([^"]+)"',
      ).allMatches(backend.split('var GSTStates').last.split('\n}').first))
        m[1]!: m[2]!,
    };
    expect(gstStates, states);
    expect(backend, contains('`${gstinPattern.pattern}`'));
    expect(backend, contains('`${hsnPattern.pattern}`'));
    expect(backend, contains('GSTRulesCurrent = $currentGstRules'));
  });

  test('field checks', () {
    for (final v in ['', '8708', '870830', '87083000']) {
      expect(validateHsn(v), isNull, reason: v);
    }
    for (final v in ['870', '87083', '87O8', '८७०८']) {
      expect(validateHsn(v), isNotNull, reason: v);
    }
    expect(validateGstin(' 27abcde1234f1z5 '), isNull);
    expect(validateGstin('27ABC'), isNotNull);
    expect(validateGstin('88ABCDE1234F1Z5'), isNotNull); // no such state
    expect(formatRate(18), '18');
    expect(formatRate(2.5), '2.5');
    expect(formatRate(10), '10');
  });

  test('place of supply', () {
    final g = _garage();
    expect(placeOfSupply(g, null), (code: '27', interState: false));
    expect(placeOfSupply(g, _customer(state: '29')), (
      code: '29',
      interState: true,
    ));
    expect(
      placeOfSupply(g, _customer(gstin: '24ABCDE1234F1Z5', state: '27')),
      (code: '24', interState: true),
    );
    expect(
      placeOfSupply(_garage(composition: true), _customer(state: '29')).code,
      '',
    );
    expect(_bill([_line(100)], place: '04').taxLines[1].name, 'UTGST');
  });

  test('garages that cannot charge GST bill without it', () {
    for (final g in [_garage(gstin: ''), _garage(composition: true)]) {
      expect(billableItems(g, [_line(100)]).single.taxPercent, 0);
    }
    expect(
      billableItems(_garage(), [_line(100, labour: true)]).single.hsnCode,
      defaultLabourSac,
    );
    expect(billDocType(_garage(gstin: ''), taxed: false), 'Bill');
    expect(billDocType(_garage(composition: true), taxed: false), 'Bill of supply');
    expect(billDocType(_garage(composition: true), taxed: true), 'Tax invoice');
  });

  test('warns about ended rates and missing codes', () {
    final b2b = _customer(gstin: '27ABCDE1234F1Z5');
    expect(gstWarnings(_garage(), [_line(1, tax: 28)], null), hasLength(1));
    expect(gstWarnings(_garage(), [_line(1)], b2b).single, contains('Wiper'));
    expect(gstWarnings(_garage(), [_line(1, hsn: '8512')], b2b), isEmpty);
    expect(gstWarnings(_garage(), [_line(1)], _customer()), isEmpty);
  });

  test('details survive the trip to and from the server', () {
    final sent = invoiceToJson(_bill([_line(1, hsn: '8512')], inter: true));
    expect(sent['gstRules'], 1);
    expect(sent.containsKey('placeOfSupply'), isFalse); // server decides
    final back = invoiceFromJson({
      ...sent,
      'interState': true,
      'placeOfSupply': '29',
    });
    expect(back.interState, isTrue);
    expect(back.placeOfSupply, '29');
    expect(back.items.single.hsnLabel, 'HSN 8512');
    sent.remove('gstRules');
    expect(invoiceFromJson(sent).gstRules, 0);
    final c = customerFromJson(customerToJson(_customer(state: '29')));
    expect(c.stateCode, '29');
  });

  test('saving fills in the GST details; old estimates stay as they were', () async {
    final provider = GarageProvider(MockGarageRepository());
    await provider.load();
    addTearDown(provider.dispose);
    final c = await provider.addCustomer(_customer(state: '29'));
    final bill = await provider.addInvoice(
      _bill([_line(99.5)], rules: 0, place: '').copyWith(customerId: c.id),
    );
    expect(bill.taxLines.single.label, 'IGST (18%)');
    expect(bill.grandTotal, 117.41);

    final old = Quotation(
      id: 'q',
      quotationNumber: 'E',
      customerId: c.id,
      vehicleId: 'v',
      kmReading: 0,
      items: [_line(99.5)],
      perItemTax: true,
    );
    expect(provider.quoteWithGst(old).taxLines.first.name, 'CGST');
    expect(provider.quoteWithGst(old).grandTotal, closeTo(117.41, 1e-9));
  });

  Future<void> open(
    WidgetTester tester,
    GarageProvider provider,
    void Function(BuildContext) onTap,
  ) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await provider.load();
    addTearDown(provider.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<GarageProvider>.value(
        value: provider,
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => onTap(context),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    // Fonts load outside the fake clock; let them land before the test goes on.
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();
  }

  testWidgets('nothing is sent while the customer GSTIN is wrong', (
    tester,
  ) async {
    final repo = _Recorder();
    final existing = _customer(state: '27');
    await open(
      tester,
      repo,
      (context) => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => AddCustomerScreen(customerToEdit: existing),
        ),
      ),
    );
    final gstin = find.widgetWithText(TextFormField, 'GSTIN (Optional)');
    await tester.ensureVisible(gstin);
    await tester.enterText(gstin, '29abc');
    final save = find.textContaining(RegExp('^(Save|Update)')).last;
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('Enter a valid 15-character GSTIN'), findsOneWidget);
    expect(repo.saved, isNull);

    await tester.enterText(gstin, '29abcde1234f1z5');
    await tester.pump();
    expect(find.text('Karnataka (29)'), findsWidgets);
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(repo.saved?.gstin, '29ABCDE1234F1Z5');
    expect(repo.saved?.stateCode, '29');
  });

  testWidgets('a line keeps its values while the HSN code is wrong', (
    tester,
  ) async {
    MaintenanceItem? result;
    await open(
      tester,
      GarageProvider(MockGarageRepository()),
      (context) async => result = await showEditItemDialog(context, _line(100)),
    );
    final hsn = find.widgetWithText(TextFormField, 'HSN code (optional)');
    await tester.enterText(hsn, '870');
    await tester.tap(find.text('Update item'));
    await tester.pumpAndSettle();
    expect(find.text('Use 4, 6 or 8 digits'), findsOneWidget);
    expect(result, isNull);
    await tester.enterText(hsn, '8708');
    await tester.tap(find.text('Update item'));
    await tester.pumpAndSettle();
    expect(result?.hsnCode, '8708');
  });

  // Last: it loads real fonts, whose late events would land in a form test.
  testWidgets('PDF and message of an inter-state and a composition bill', (
    tester,
  ) async {
    final out = Platform.environment['PDF_OUT'];
    for (final (name, garage, bill) in [
      (
        'inter',
        _garage(),
        _bill(
          [_line(99.5, hsn: '851240'), _line(500, labour: true, hsn: '998714')],
          inter: true,
          place: '29',
        ),
      ),
      (
        'local',
        _garage(),
        _bill([_line(99.5, hsn: '851240')]),
      ),
      (
        'composition',
        _garage(composition: true),
        _bill([_line(99.5, tax: 0)], place: ''),
      ),
    ]) {
      final pdf = await tester.runAsync(
        () => buildInvoicePdf(
          invoice: bill,
          profile: garage,
          customer: _customer(gstin: '29ABCDE1234F1Z5'),
        ),
      );
      expect(latin1.decode(pdf!.sublist(0, 5)), '%PDF-');
      if (out != null) File('$out/gst_$name.pdf').writeAsBytesSync(pdf);
    }
    expect(
      billMessage(
        invoice: _bill([_line(1, tax: 0)]),
        profile: _garage(composition: true),
      ),
      contains('Your bill of supply INV-1'),
    );
  });
}

class _Recorder extends GarageProvider {
  _Recorder() : super(MockGarageRepository());

  Customer? saved;

  @override
  Future<Customer> updateCustomer(Customer customer) async => saved = customer;
}
