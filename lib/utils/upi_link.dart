import '../data/garage_profile.dart';
import '../models/invoice.dart';

/// UPI payment link for exactly what is still owed on [invoice], or null when
/// there is nothing to collect (paid, cancelled) or the garage has no UPI ID.
/// The bill on screen and its PDF both turn this into the "Scan to pay" QR.
String? upiPayLink(Invoice invoice, GarageProfile profile) {
  final upiId = profile.upiId.trim();
  // balanceDue is already 0 for cancelled bills.
  if (upiId.isEmpty || invoice.balanceDue <= 0) return null;
  return 'upi://pay?pa=$upiId'
      '&pn=${Uri.encodeComponent(profile.name)}'
      '&am=${invoice.balanceDue.toStringAsFixed(2)}&cu=INR';
}
