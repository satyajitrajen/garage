import 'package:intl/intl.dart';

class CurrencyFormatter {
  static final NumberFormat _currencyFormat = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 0,
  );

  static final NumberFormat _decimalCurrencyFormat = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 2,
  );

  /// Bills and estimates show paise. Lists keep whole rupees via [format].
  static String formatBill(double amount) => format(amount, showDecimals: true);

  /// Whole rupees when the amount is whole, otherwise paise — so a ₹330.40
  /// bill never shows as ₹330 in a list while its detail says ₹330.40.
  static String formatExact(double amount) {
    final paise = (amount * 100).round();
    return format(amount, showDecimals: paise % 100 != 0);
  }

  static String format(double amount, {bool showDecimals = false}) {
    if (showDecimals) {
      return _decimalCurrencyFormat.format(amount);
    }
    return _currencyFormat.format(amount);
  }

  static String formatCompact(double amount) {
    if (amount >= 100000) {
      return '₹${(amount / 100000).toStringAsFixed(1)}L';
    } else if (amount >= 1000) {
      return '₹${(amount / 1000).toStringAsFixed(1)}k';
    }
    return format(amount);
  }
}
