import '../data/garage_profile.dart';
import '../models/customer.dart';
import '../models/invoice.dart';

/// The garage as printed on [invoice]: its name, address and GST details from
/// the day the bill was issued, the rest from today. An address that was blank
/// then is taken from today; a blank GSTIN stays blank, because it decides what
/// kind of document this is. Mirrors `Invoice.AsIssued` in the backend.
GarageProfile sellerOnBill(Invoice invoice, GarageProfile today) {
  final seller = invoice.seller;
  if (seller == null) return today;
  final hasAddress = '${seller.addressLine}${seller.city}'.trim().isNotEmpty;
  return GarageProfile(
    name: seller.name,
    tagline: today.tagline,
    addressLine: hasAddress ? seller.addressLine : today.addressLine,
    city: hasAddress ? seller.city : today.city,
    phone: today.phone,
    email: today.email,
    gstin: seller.gstin,
    upiId: today.upiId,
    compositionScheme: seller.compositionScheme,
  );
}

/// The customer as printed on [invoice], like [sellerOnBill].
Customer? buyerOnBill(Invoice invoice, Customer? today) {
  final buyer = invoice.buyer;
  if (buyer == null) return today;
  return Customer(
    id: invoice.customerId,
    name: buyer.name,
    phone: today?.phone ?? '',
    whatsappNumber: today?.whatsappNumber,
    email: today?.email,
    address: buyer.address.trim().isNotEmpty ? buyer.address : today?.address,
    gstin: buyer.gstin,
    stateCode: today?.stateCode,
    notes: today?.notes,
    createdAt: today?.createdAt,
  );
}
