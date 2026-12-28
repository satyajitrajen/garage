import 'package:flutter/material.dart';
import 'package:garage_manager/theme/app_fonts.dart';
import 'package:provider/provider.dart';

import '../../utils/gst_rules.dart';
import '../../widgets/form_surfaces.dart';
import '../../data/api/api_exception.dart';
import '../../data/app_config.dart';
import '../../data/garage_profile.dart';
import '../../providers/garage_provider.dart';
import '../../theme/app_palette.dart';
import '../../theme/app_text.dart';
import '../../utils/app_snack_bar.dart';

/// Edits the garage profile printed on every invoice / estimate (name,
/// GSTIN, address, UPI) and the business defaults in [AppConfig].
class GarageSettingsScreen extends StatefulWidget {
  const GarageSettingsScreen({super.key});

  @override
  State<GarageSettingsScreen> createState() => _GarageSettingsScreenState();
}

class _GarageSettingsScreenState extends State<GarageSettingsScreen> {
  final _formKey = GlobalKey<FormState>();
  late final Map<String, TextEditingController> _c;
  late double _defaultTax;
  late List<double> _taxOptions;
  bool _isSaving = false;

  late bool _composition;

  @override
  void initState() {
    super.initState();
    final provider = context.read<GarageProvider>();
    final p = provider.profile;
    final c = provider.config;
    _c = {
      'name': TextEditingController(text: p.name),
      'tagline': TextEditingController(text: p.tagline),
      'address': TextEditingController(text: p.addressLine),
      'city': TextEditingController(text: p.city),
      'phone': TextEditingController(text: p.phone),
      'email': TextEditingController(text: p.email),
      'gstin': TextEditingController(text: p.gstin),
      'upi': TextEditingController(text: p.upiId),
      'dueDays': TextEditingController(text: '${c.invoiceDueDays}'),
      'workingDays': TextEditingController(text: '${c.workingDaysPerMonth}'),
      'deliveryHours': TextEditingController(
        text: '${c.promisedDeliveryHours}',
      ),
      'receivedBy': TextEditingController(text: c.defaultReceivedBy),
      'notes': TextEditingController(text: c.invoiceNotes),
      'terms': TextEditingController(text: c.invoiceTerms),
    };
    _composition = p.compositionScheme;
    _defaultTax = c.defaultTaxPercent;
    _taxOptions = List.of(c.taxPercentOptions);
  }

  @override
  void dispose() {
    for (final controller in _c.values) {
      controller.dispose();
    }
    super.dispose();
  }

  String _t(String key) => _c[key]!.text.trim();

  String? _intInRange(String? v, int min, int max) {
    final n = int.tryParse(v?.trim() ?? '');
    if (n == null || n < min || n > max) return 'Enter $min–$max';
    return null;
  }

  Future<void> _save() async {
    if (_isSaving || !_formKey.currentState!.validate()) return;
    final provider = context.read<GarageProvider>();
    final old = provider.config;
    final profile = GarageProfile(
      name: _t('name'),
      tagline: _t('tagline'),
      addressLine: _t('address'),
      city: _t('city'),
      phone: _t('phone'),
      email: _t('email'),
      gstin: _t('gstin').toUpperCase(),
      upiId: _t('upi'),
      compositionScheme: _composition,
    );
    final config = AppConfig(
      defaultTaxPercent: _defaultTax,
      taxPercentOptions: _taxOptions,
      invoiceDueDays: int.parse(_t('dueDays')),
      quotationValidityOptions: old.quotationValidityOptions,
      workingDaysPerMonth: int.parse(_t('workingDays')),
      promisedDeliveryHours: int.parse(_t('deliveryHours')),
      invoiceNotes: _t('notes'),
      invoiceTerms: _t('terms'),
      defaultReceivedBy: _t('receivedBy').isEmpty
          ? old.defaultReceivedBy
          : _t('receivedBy'),
    );
    setState(() => _isSaving = true);
    try {
      await provider.updateSettings(profile, config);
      if (!mounted) return;
      showAppSnackBar(
        context,
        'Garage settings saved',
        type: SnackBarType.success,
      );
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        e is ApiException ? e.userMessage : 'Could not save settings.',
        type: SnackBarType.error,
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Widget _field(
    String key,
    String label, {
    IconData? icon,
    TextInputType? keyboard,
    int maxLines = 1,
    String? Function(String?)? validator,
    TextCapitalization caps = TextCapitalization.none,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextFormField(
        controller: _c[key],
        keyboardType: keyboard,
        maxLines: maxLines,
        textCapitalization: caps,
        validator: validator,
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: icon == null ? null : Icon(icon),
        ),
      ),
    );
  }

  Widget _section(String title) => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 12),
    child: Text(
      title,
      style: AppFonts.body(
        fontSize: AppText.body,
        fontWeight: FontWeight.w600,
        color: context.palette.textPrimary,
      ),
    ),
  );

  Future<void> _addTaxOption() async {
    final controller = TextEditingController();
    String? error;
    // Bottom sheet (was a popup); an invalid rate now says why instead of
    // the Add button silently doing nothing.
    final value = await showFormSheet<double>(
      context,
      title: 'Add GST rate',
      subtitle: 'Shows up as a choice when you add parts and labour.',
      builder: (ctx, setSheetState) {
        void submit() {
          final v = double.tryParse(controller.text.trim());
          if (v == null || v < 0 || v > 100) {
            setSheetState(() => error = 'Enter a rate between 0 and 100');
            return;
          }
          Navigator.pop(ctx, v);
        }

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: controller,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onSubmitted: (_) => submit(),
              decoration: InputDecoration(
                labelText: 'GST rate',
                suffixText: '%',
                errorText: error,
              ),
            ),
            const SizedBox(height: 16),
            FormPrimaryButton(label: 'Add rate', onPressed: submit),
          ],
        );
      },
    );
    controller.dispose();
    if (value != null && !_taxOptions.contains(value)) {
      setState(() => _taxOptions = [..._taxOptions, value]..sort());
    }
  }

  String _pct(double v) =>
      v == v.roundToDouble() ? '${v.toStringAsFixed(0)}%' : '$v%';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // Save pinned at the bottom (it sat under the home indicator at the end
      // of a long form).
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: FormPrimaryButton(
          label: 'Save settings',
          icon: Icons.check_rounded,
          busy: _isSaving,
          onPressed: _save,
        ),
      ),
      appBar: AppBar(
        title: Text(
          'Garage settings',
          style: AppFonts.body(fontWeight: FontWeight.w700),
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            _section('Bill header'),
            _field(
              'name',
              'Garage name *',
              icon: Icons.store_rounded,
              caps: TextCapitalization.words,
              validator: (v) =>
                  (v ?? '').trim().isEmpty ? 'Garage name is required' : null,
            ),
            _field('tagline', 'Tagline', icon: Icons.short_text_rounded),
            _field('address', 'Address', icon: Icons.location_on_outlined),
            _field('city', 'City / State', icon: Icons.location_city_rounded),
            _field(
              'phone',
              'Phone',
              icon: Icons.phone_rounded,
              keyboard: TextInputType.phone,
            ),
            _field(
              'email',
              'Email',
              icon: Icons.email_outlined,
              keyboard: TextInputType.emailAddress,
            ),
            _field(
              'gstin',
              'GSTIN',
              icon: Icons.receipt_long_rounded,
              caps: TextCapitalization.characters,
              validator: validateGstin,
            ),
            _field(
              'upi',
              'UPI ID (for payment QR)',
              icon: Icons.qr_code_rounded,
              validator: (v) {
                final s = (v ?? '').trim();
                if (s.isEmpty || s.contains('@')) return null;
                return 'UPI ID looks like name@bank';
              },
            ),
            _section('GST'),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _composition,
              title: Text(
                'Composition scheme',
                style: AppFonts.body(fontSize: AppText.body),
              ),
              subtitle: Text(
                'Turn on only if you are registered under it. Bills are then '
                'made without GST, as a bill of supply.',
                style: AppFonts.body(
                  fontSize: AppText.label,
                  color: context.palette.textMuted,
                ),
              ),
              onChanged: (v) => setState(() => _composition = v),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final rate in _taxOptions)
                  ChoiceChip(
                    label: Text(_pct(rate)),
                    selected: rate == _defaultTax,
                    onSelected: (_) => setState(() => _defaultTax = rate),
                  ),
                ActionChip(
                  avatar: const Icon(Icons.add, size: 16),
                  label: const Text('Rate'),
                  onPressed: _addTaxOption,
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 14),
              child: Text(
                'Selected rate is the default on new bills.'
                '${endedGstRates.contains(_defaultTax) ? ' 12% and 28% GST ended on 22 Sep 2025; choose another.' : ''}',
                style: AppFonts.body(
                  fontSize: AppText.label,
                  color: context.palette.textMuted,
                ),
              ),
            ),
            _section('Defaults'),
            _field(
              'dueDays',
              'Bill due in (days)',
              keyboard: TextInputType.number,
              validator: (v) => _intInRange(v, 0, 1000),
            ),
            _field(
              'deliveryHours',
              'Promised delivery (hours)',
              keyboard: TextInputType.number,
              validator: (v) => _intInRange(v, 0, 1000),
            ),
            _field(
              'workingDays',
              'Working days per month (payroll)',
              keyboard: TextInputType.number,
              validator: (v) => _intInRange(v, 1, 31),
            ),
            _field('receivedBy', 'Payments received by'),
            _field('notes', 'Bill notes', maxLines: 2),
            _field('terms', 'Terms & conditions', maxLines: 3),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}
