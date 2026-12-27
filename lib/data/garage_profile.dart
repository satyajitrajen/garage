class GarageProfile {
  const GarageProfile({
    required this.name,
    required this.tagline,
    required this.addressLine,
    required this.city,
    required this.phone,
    required this.email,
    required this.gstin,
    required this.upiId,
    this.compositionScheme = false,
  });

  final String name;
  final String tagline;
  final String addressLine;
  final String city;
  final String phone;
  final String email;
  final String gstin;
  final String upiId;

  /// Pays GST under the composition scheme, so it can't charge it on bills.
  final bool compositionScheme;

  bool get chargesGst => gstin.trim().isNotEmpty && !compositionScheme;
}
