/// Display formatting for Indian mobile numbers: "9876543210" →
/// "98765 43210", "+919876543210" → "+91 98765 43210". Anything else is
/// returned unchanged (landlines, foreign numbers, partial input).
String formatPhone(String raw) {
  final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.length == 10) {
    return '${digits.substring(0, 5)} ${digits.substring(5)}';
  }
  if (digits.length == 12 && digits.startsWith('91')) {
    return '+91 ${digits.substring(2, 7)} ${digits.substring(7)}';
  }
  return raw;
}
