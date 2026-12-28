/// GST math and lists shared by bills and estimates. Mirrors
/// backend/internal/models/gst.go; test/gst_rules_test.dart checks both
/// against the same cases and keeps the lists equal.
library;

import '../data/garage_profile.dart';
import '../models/customer.dart';
import '../models/maintenance_item.dart';

/// `gstRules` of documents made from now on. 0 = older documents, whose
/// totals must stay as they were issued.
const int currentGstRules = 1;

/// SAC printed on labour lines that have no code of their own: maintenance
/// and repair of transport machinery and equipment.
const String defaultLabourSac = '998714';

const int maxHsnLength = 8;
const int gstinLength = 15;

final RegExp gstinPattern = RegExp(
  r'^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z][1-9A-Z]Z[0-9A-Z]$',
);
final RegExp hsnPattern = RegExp(r'^([0-9]{4}|[0-9]{6}|[0-9]{8})$');

const Map<String, String> gstStates = {
  '01': 'Jammu and Kashmir',
  '02': 'Himachal Pradesh',
  '03': 'Punjab',
  '04': 'Chandigarh',
  '05': 'Uttarakhand',
  '06': 'Haryana',
  '07': 'Delhi',
  '08': 'Rajasthan',
  '09': 'Uttar Pradesh',
  '10': 'Bihar',
  '11': 'Sikkim',
  '12': 'Arunachal Pradesh',
  '13': 'Nagaland',
  '14': 'Manipur',
  '15': 'Mizoram',
  '16': 'Tripura',
  '17': 'Meghalaya',
  '18': 'Assam',
  '19': 'West Bengal',
  '20': 'Jharkhand',
  '21': 'Odisha',
  '22': 'Chhattisgarh',
  '23': 'Madhya Pradesh',
  '24': 'Gujarat',
  '26': 'Dadra and Nagar Haveli and Daman and Diu',
  '27': 'Maharashtra',
  '29': 'Karnataka',
  '30': 'Goa',
  '31': 'Lakshadweep',
  '32': 'Kerala',
  '33': 'Tamil Nadu',
  '34': 'Puducherry',
  '35': 'Andaman and Nicobar Islands',
  '36': 'Telangana',
  '37': 'Andhra Pradesh',
  '38': 'Ladakh',
  '97': 'Other Territory',
};

/// Union territories without their own legislature: UTGST, not SGST.
const Set<String> _utgstStates = {'04', '26', '31', '35', '38'};

/// State code a valid GSTIN starts with, else null. Codes retired by a merger
/// or split map to the state's present code.
String? stateOfGstin(String? gstin) {
  final value = gstin?.trim().toUpperCase() ?? '';
  if (!gstinPattern.hasMatch(value)) return null;
  final code = switch (value.substring(0, 2)) {
    '25' => '26',
    '28' => '37',
    final code => code,
  };
  return gstStates.containsKey(code) ? code : null;
}

/// "Maharashtra (27)", or null when [code] is blank or unknown.
String? stateLabel(String code) =>
    gstStates.containsKey(code) ? '${gstStates[code]} ($code)' : null;

/// Error text for a GSTIN field, null when blank or valid.
String? validateGstin(String? value) {
  final v = value?.trim() ?? '';
  return v.isEmpty || stateOfGstin(v) != null
      ? null
      : 'Enter a valid 15-character GSTIN';
}

/// Error text for an HSN/SAC field, null when blank or valid.
String? validateHsn(String? value) {
  final v = value?.trim() ?? '';
  return v.isEmpty || hsnPattern.hasMatch(v) ? null : 'Use 4, 6 or 8 digits';
}

/// State a bill is supplied to, and whether that makes it inter-state. A
/// customer without a recorded state counts as local.
({String code, bool interState}) placeOfSupply(
  GarageProfile profile,
  Customer? customer,
) {
  final seller = stateOfGstin(profile.gstin);
  if (!profile.chargesGst || seller == null) {
    return (code: '', interState: false);
  }
  final recorded = customer?.stateCode ?? '';
  final buyer =
      stateOfGstin(customer?.gstin) ?? (recorded.isEmpty ? seller : recorded);
  return (code: buyer, interState: buyer != seller);
}

/// [items] as they go on a new bill or estimate: no GST when the garage can't
/// charge it, and a SAC on labour lines without one.
List<MaintenanceItem> billableItems(
  GarageProfile profile,
  List<MaintenanceItem> items,
) => [
  for (final item in items)
    if (!profile.chargesGst)
      item.copyWith(taxPercent: 0)
    else if (item.isLabour && (item.hsnCode ?? '').isEmpty)
      item.copyWith(hsnCode: defaultLabourSac)
    else
      item,
];

/// Things to put right before billing [items] to [customer].
List<String> gstWarnings(
  GarageProfile profile,
  List<MaintenanceItem> items,
  Customer? customer,
) {
  if (!profile.chargesGst) return const [];
  String names(Iterable<MaintenanceItem> list) =>
      list.map((i) => i.name).toSet().join(', ');
  final ended = items.where((i) => endedGstRates.contains(i.taxPercent));
  final noCode = (customer?.gstin ?? '').trim().isEmpty
      ? const <MaintenanceItem>[]
      : items.where((i) => !i.isLabour && (i.hsnCode ?? '').isEmpty);
  return [
    if (ended.isNotEmpty)
      '12% and 28% GST ended on 22 Sep 2025. Check the rate of: ${names(ended)}.',
    if (noCode.isNotEmpty)
      'This customer has a GSTIN, so the bill needs HSN codes. Missing on: '
          '${names(noCode)}.',
  ];
}

const List<double> endedGstRates = [12, 28];

/// Name of the document, going by who issues it and whether it carries tax.
String billDocType(GarageProfile profile, {required bool taxed}) {
  if (profile.gstin.trim().isEmpty) return 'Bill';
  if (profile.compositionScheme && !taxed) return 'Bill of supply';
  return 'Tax invoice';
}

/// Wording a composition dealer must print on every bill of supply.
const String compositionNote =
    'Composition taxable person, not eligible to collect tax on supplies';

/// Rounds rupees to whole paise, halves up. The nudge keeps an exact half
/// (8.955) from falling just below it as a binary fraction.
int toPaise(double v) => (v * 100 + 0.5 + 1e-6).floor();

/// One tax of a document, e.g. CGST at 9% of an 18% rate.
class TaxLine {
  const TaxLine(this.name, this.rate, this.gstRate, this.paise);

  final String name;
  final double rate;
  final double gstRate;
  final int paise;

  double get amount => paise / 100;
  String get label => '$name (${formatRate(rate)}%)';
}

/// "9", "2.5", "0.125": no trailing zeros.
String formatRate(double rate) =>
    rate.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');

/// Totals of a bill or estimate. On [gstRules] 0 this is the original math:
/// nothing rounded, always split into CGST and SGST for display.
class GstTotals {
  GstTotals({
    required List<MaintenanceItem> items,
    required double discount,
    required double taxPercent,
    required bool perItemTax,
    required int gstRules,
    required bool interState,
    required String placeOfSupply,
  }) {
    final rounded = gstRules >= 1;
    final byRate = <double, double>{};
    for (final item in items) {
      final amount = rounded
          ? toPaise(item.taxableAmount) / 100
          : item.taxableAmount;
      if (item.isLabour) {
        labour += amount;
      } else {
        parts += amount;
      }
      final rate = perItemTax ? item.taxPercent : taxPercent;
      byRate[rate] = (byRate[rate] ?? 0) + amount;
    }
    final gross = parts + labour;
    taxable = (gross - discount).clamp(0, double.infinity).toDouble();
    if (rounded) taxable = toPaise(taxable) / 100;
    final factor = gross > 0
        ? (gross - discount).clamp(0, double.infinity) / gross
        : 0.0;
    final rates = byRate.keys.where((r) => r > 0).toList()..sort();
    final local = _utgstStates.contains(placeOfSupply) ? 'UTGST' : 'SGST';
    for (final rate in rates) {
      final base = byRate[rate]! * factor;
      if (!rounded) {
        final amount = base * rate / 100;
        tax[rate] = amount;
        final paise = (amount * 100).round();
        final half = paise ~/ 2;
        lines
          ..add(TaxLine('CGST', rate / 2, rate, half))
          ..add(TaxLine('SGST', rate / 2, rate, paise - half));
      } else if (interState) {
        lines.add(TaxLine('IGST', rate, rate, toPaise(base * rate / 100)));
        tax[rate] = lines.last.amount;
      } else {
        final half = toPaise(base * rate / 200);
        lines
          ..add(TaxLine('CGST', rate / 2, rate, half))
          ..add(TaxLine(local, rate / 2, rate, half));
        tax[rate] = half * 2 / 100;
      }
    }
    totalTax = tax.values.fold(0.0, (sum, amount) => sum + amount);
    grand = taxable + totalTax;
    if (rounded) grand = (grand * 100).round() / 100;
  }

  double parts = 0;
  double labour = 0;
  late double taxable;

  /// Tax amount per GST rate, in rate order.
  final Map<double, double> tax = {};
  final List<TaxLine> lines = [];
  late double totalTax;
  late double grand;
}
