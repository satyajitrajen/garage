import 'package:flutter/material.dart';
import 'package:garage_manager/theme/app_fonts.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/api/api_exception.dart';
import '../../providers/auth_provider.dart';
import '../../services/apple_iap_service.dart';
import '../../theme/app_text.dart';
import '../../utils/app_snack_bar.dart';
import '../../utils/currency_formatter.dart';
import '../../utils/date_formatter.dart';
import '../../utils/error_message.dart';

/// Display label for a backend subscription status ("past_due" → "Past due").
String subscriptionStatusLabel(String status) => switch (status) {
  'trialing' => 'Trial',
  'active' => 'Active',
  'past_due' => 'Past due',
  'cancelled' => 'Cancelled',
  'suspended' => 'Suspended',
  _ =>
    status.isEmpty
        ? 'Unknown'
        : status[0].toUpperCase() + status.substring(1).replaceAll('_', ' '),
};

/// Whether this garage uses the app free now, with or without an end date.
/// False for a garage with a paid plan.
bool isFreeOffer(Map<String, dynamic>? billing) => billing?['is_free'] == true;

/// End of the free period in a billing response, null when it has none.
DateTime? freeUntil(Map<String, dynamic>? billing) => isFreeOffer(billing)
    ? DateTime.tryParse((billing?['trial_ends_at'] as String?) ?? '')?.toLocal()
    : null;

/// Whether the garage has a plan that another one must not be added to, because
/// both would be charged. A Razorpay plan whose renewal failed does not count:
/// the server stops it when an App Store plan is bought.
bool hasLivePlan(Map<String, dynamic>? billing) {
  if (((billing?['provider_subscription_id'] as String?) ?? '').isEmpty) {
    return false;
  }
  final status = billing?['subscription_status'] ?? billing?['status'];
  return status == 'active' ||
      (status == 'past_due' && billing?['provider'] == 'apple');
}

/// Whether the last payment of a plan bought outside the App Store failed.
bool outsidePaymentFailed(Map<String, dynamic>? billing) =>
    ((billing?['provider_subscription_id'] as String?) ?? '').isNotEmpty &&
    billing?['provider'] != 'apple' &&
    (billing?['subscription_status'] ?? billing?['status']) == 'past_due';

/// SaaS subscription screen: trial countdown, plan status, checkout, and
/// cancel. On iOS plans are bought through Apple in-app purchase (App Store
/// rule 3.1.1) and verified by the server. Elsewhere the server creates a
/// Razorpay subscription and hands back its hosted payment page; the app
/// opens it in the browser and re-reads status when the user comes back
/// (activation arrives by webhook).
class BillingScreen extends StatefulWidget {
  const BillingScreen({super.key});

  @override
  State<BillingScreen> createState() => _BillingScreenState();
}

class _BillingScreenState extends State<BillingScreen>
    with WidgetsBindingObserver {
  Map<String, dynamic>? _billing;
  bool _loading = true;
  String? _error;
  bool _awaitingPayment = false;

  // iOS in-app purchase state — only touched when StoreKit is required.
  AppleIapService? _iap;
  List<ProductDetails> _products = const [];
  String? _productsError;
  bool _purchasing = false;

  static const _termsUrl = 'https://garage.nexorytechnologies.com/terms';
  static const _privacyUrl = 'https://garage.nexorytechnologies.com/privacy';
  static const _manageUrl = 'https://apps.apple.com/account/subscriptions';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (AppleIapService.isSupported) {
      final iap = AppleIapService.instance;
      _iap = iap;
      iap.onVerify = context.read<AuthProvider>().verifyApplePurchase;
      iap.events.addListener(_onIapEvent);
      iap.start();
    }
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _iap?.events.removeListener(_onIapEvent);
    super.dispose();
  }

  /// Last day of the free period the server is running, if any.
  DateTime? get _freeUntil => freeUntil(_billing);

  bool get _isApple => (_billing?['provider'] as String?) == 'apple';

  Future<void> _loadProducts() async {
    final iap = _iap;
    if (iap == null) return;
    final b = _billing ?? {};
    final ids = {
      (b['apple_product_monthly'] as String?) ??
          'com.nexory.garage.pro.monthly',
      (b['apple_product_yearly'] as String?) ?? 'com.nexory.garage.pro.yearly',
    };
    try {
      final products = await iap.loadProducts(ids);
      products.sort((a, b) => a.rawPrice.compareTo(b.rawPrice));
      if (!mounted) return;
      setState(() {
        _products = products;
        _productsError = products.isEmpty
            ? 'Plans are not available right now.'
            : null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(
        () => _productsError = 'Could not load plans from the App Store.',
      );
    }
  }

  Future<void> _buyApple(ProductDetails product) async {
    final iap = _iap;
    final gid = context.read<AuthProvider>().garageId;
    if (iap == null || gid == null) return;
    setState(() => _purchasing = true);
    try {
      // The plan may have been paid on another device since this page opened.
      final latest = await context.read<AuthProvider>().fetchBilling();
      if (!mounted) return;
      if (hasLivePlan(latest)) {
        setState(() {
          _billing = latest;
          _purchasing = false;
        });
        showAppSnackBar(context, 'This garage already has a plan.');
        return;
      }
      await iap.buy(product, garageId: gid);
    } catch (_) {
      if (!mounted) return;
      setState(() => _purchasing = false);
      showAppSnackBar(
        context,
        'Could not start the purchase.',
        type: SnackBarType.error,
      );
    }
  }

  Future<void> _restoreApple() async {
    final iap = _iap;
    if (iap == null) return;
    setState(() => _purchasing = true);
    try {
      await iap.restore();
    } catch (_) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        'Could not restore purchases.',
        type: SnackBarType.error,
      );
    } finally {
      // Restore with nothing to restore sends no event.
      Future.delayed(const Duration(seconds: 4), () {
        if (mounted) setState(() => _purchasing = false);
      });
    }
  }

  void _onIapEvent() {
    final e = _iap?.events.value;
    if (e == null || !mounted) return;
    if (e.kind != IapEventKind.pending) setState(() => _purchasing = false);
    switch (e.kind) {
      case IapEventKind.pending:
        break;
      case IapEventKind.purchased:
        showAppSnackBar(context, 'Subscription active. Thank you!');
        _load();
      case IapEventKind.restored:
        showAppSnackBar(context, 'Purchases restored.');
        _load();
      case IapEventKind.cancelled:
        break;
      case IapEventKind.error:
        showAppSnackBar(
          context,
          e.message ?? 'Purchase failed.',
          type: SnackBarType.error,
        );
    }
  }

  Future<void> _open(String url) =>
      launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Back from the payment page: the webhook may already have activated
    // the subscription.
    if (state == AppLifecycleState.resumed && _awaitingPayment) {
      _awaitingPayment = false;
      _load();
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final auth = context.read<AuthProvider>();
      // Memberships can be empty after a partial session restore; refresh so
      // owner plans aren't hidden behind "only the workshop owner…".
      if (auth.memberships.isEmpty || !auth.isOwner) {
        try {
          await auth.refreshIdentity();
        } catch (_) {}
      }
      final b = await auth.fetchBilling();
      if (!mounted) return;
      setState(() {
        _billing = b;
        _error = null;
      });
      if (AppleIapService.isSupported && _products.isEmpty) _loadProducts();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.userMessage);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Could not load billing status.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _checkout(String plan) async {
    try {
      final res = await context.read<AuthProvider>().startCheckout(plan: plan);
      if (!mounted) return;
      if (res['configured'] == false) {
        showAppSnackBar(
          context,
          (res['message'] as String?) ?? 'Payment not configured.',
        );
        return;
      }
      final url = Uri.tryParse((res['short_url'] as String?) ?? '');
      if (url == null || !url.hasScheme) {
        showAppSnackBar(
          context,
          'Checkout link missing. Please try again.',
          type: SnackBarType.error,
        );
        return;
      }
      _awaitingPayment = true;
      final opened = await launchUrl(url, mode: LaunchMode.externalApplication);
      if (!mounted) return;
      if (!opened) {
        _awaitingPayment = false;
        showAppSnackBar(
          context,
          'Could not open the payment page.',
          type: SnackBarType.error,
        );
        return;
      }
      showAppSnackBar(
        context,
        'Complete payment in the browser. Your plan activates automatically.',
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      showAppSnackBar(context, errorMessage(e), type: SnackBarType.error);
    } catch (_) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        'Checkout failed. Please try again.',
        type: SnackBarType.error,
      );
    }
  }

  bool _cancelling = false;

  Future<void> _cancel() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel subscription?'),
        content: const Text(
          'You will not be charged again. You keep full access until the end of '
          'the period you have paid for, and you can subscribe again anytime.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep plan'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Cancel subscription'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _cancelling = true);
    try {
      final until = await context.read<AuthProvider>().cancelBilling();
      if (!mounted) return;
      showAppSnackBar(
        context,
        until == null
            ? 'Subscription cancelled. You will not be charged again.'
            : 'Subscription cancelled. You will not be charged again, and you '
                  'have full access until ${AppDateFormatter.formatDate(until)}.',
      );
      await _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      showAppSnackBar(context, errorMessage(e), type: SnackBarType.error);
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final isOwner = auth.isOwner;
    return Scaffold(
      appBar: AppBar(title: const Text('Subscription')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_error!),
                  const SizedBox(height: 12),
                  FilledButton(onPressed: _load, child: const Text('Retry')),
                ],
              ),
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _statusCard(),
                  const SizedBox(height: 16),
                  if (isFreeOffer(_billing))
                    _freeNote(_freeUntil)
                  else if (isOwner && AppleIapService.isSupported)
                    ..._applePlans()
                  else if (isOwner && _isApple)
                    Text(
                      'This subscription is billed through the App Store. Manage it on the iPhone or iPad that bought it.',
                      style: AppFonts.body(color: Theme.of(context).hintColor),
                    )
                  else if (isOwner) ...[
                    Text(
                      'Plans',
                      style: AppFonts.body(
                        fontSize: AppText.subtitle,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _planTile(
                      'Pro Monthly',
                      'Billed every month',
                      'monthly',
                      Icons.calendar_month_rounded,
                      price: _price('price_monthly'),
                      per: 'month',
                    ),
                    const SizedBox(height: 8),
                    _planTile(
                      'Pro Yearly',
                      'Two months free vs monthly',
                      'yearly',
                      Icons.calendar_today_rounded,
                      price: _price('price_yearly'),
                      per: 'year',
                    ),
                  ] else
                    Text(
                      'Only the workshop owner can change the subscription.',
                      style: AppFonts.body(color: Theme.of(context).hintColor),
                    ),
                  // Only a live paid plan can be cancelled; during the trial
                  // there is nothing to cancel.
                  if (isOwner && _canCancel) ...[
                    const SizedBox(height: 16),
                    OutlinedButton(
                      onPressed: _cancelling ? null : _cancel,
                      child: Text(
                        _cancelling ? 'Cancelling…' : 'Cancel subscription',
                      ),
                    ),
                  ],
                ],
              ),
            ),
    );
  }

  static const _proBenefits = [
    'Unlimited job cards, estimates and GST invoices',
    'Payments, UPI QR on bills and customer dues',
    'Customers, vehicles and spare-parts price list',
    'Expenses, staff attendance, advances and payslips',
    'Team logins with per-member permissions',
  ];

  List<Widget> _applePlans() {
    final hint = AppFonts.body(
      fontSize: AppText.caption,
      color: Theme.of(context).hintColor,
    );
    final live = hasLivePlan(_billing);
    return [
      // App Review (3.1.2(c)) needs what the price buys stated next to it.
      Text(
        'Garage Pro includes',
        style: AppFonts.body(
          fontSize: AppText.subtitle,
          fontWeight: FontWeight.w700,
        ),
      ),
      const SizedBox(height: 8),
      for (final b in _proBenefits)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.check_circle_rounded,
                size: 18,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: 8),
              Expanded(child: Text(b, style: AppFonts.body())),
            ],
          ),
        ),
      const SizedBox(height: 4),
      Text(
        'Both plans include everything above for your whole team. '
        'Without an active plan your data stays viewable but read-only.',
        style: hint,
      ),
      const SizedBox(height: 16),
      Text(
        'Plans',
        style: AppFonts.body(
          fontSize: AppText.subtitle,
          fontWeight: FontWeight.w700,
        ),
      ),
      const SizedBox(height: 8),
      if (outsidePaymentFailed(_billing)) ...[
        Text(
          'The last payment for your plan failed. If you choose a plan here, '
          'it replaces the old one, which will not be charged again.',
          style: AppFonts.body(),
        ),
        const SizedBox(height: 8),
      ],
      if (live)
        Text(
          _isApple
              ? 'You already have a plan. To change or cancel it, or to update '
                    'your payment method, tap Manage.'
              : 'You already have a plan, paid outside the App Store. '
                    'You do not need to buy another one.',
          style: AppFonts.body(),
        )
      else if (_products.isEmpty && _productsError == null)
        const Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: CircularProgressIndicator()),
        )
      else if (_productsError != null)
        Card(
          child: ListTile(
            title: Text(_productsError!),
            trailing: TextButton(
              onPressed: () {
                setState(() => _productsError = null);
                _loadProducts();
              },
              child: const Text('Retry'),
            ),
          ),
        )
      else
        for (final p in _products) ...[
          _PlanActionCard(
            icon: p.id.endsWith('yearly')
                ? Icons.calendar_today_rounded
                : Icons.calendar_month_rounded,
            title: p.title.isEmpty ? p.id : p.title,
            subtitle: p.id.endsWith('yearly')
                ? '${p.price} per year · 12 months of Garage Pro, auto-renews yearly'
                : '${p.price} per month · 1 month of Garage Pro, auto-renews monthly',
            onSubscribe: _purchasing ? null : () => _buyApple(p),
          ),
          const SizedBox(height: 8),
        ],
      const SizedBox(height: 8),
      Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: _purchasing ? null : _restoreApple,
              child: const Text('Restore purchases'),
            ),
          ),
          if (_isApple && live) ...[
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton(
                onPressed: () => _open(_manageUrl),
                child: const Text('Manage'),
              ),
            ),
          ],
        ],
      ),
      if (_purchasing)
        const Padding(
          padding: EdgeInsets.only(top: 12),
          child: LinearProgressIndicator(),
        ),
      const SizedBox(height: 16),
      Text(
        'Payment is charged to your Apple ID at confirmation. The subscription '
        'renews automatically unless cancelled at least 24 hours before the '
        'end of the current period. Manage or cancel it anytime in your '
        'Apple ID settings.',
        style: hint,
      ),
      const SizedBox(height: 4),
      Wrap(
        children: [
          TextButton(
            onPressed: () => _open(_termsUrl),
            child: const Text('Terms of Use'),
          ),
          TextButton(
            onPressed: () => _open(_privacyUrl),
            child: const Text('Privacy Policy'),
          ),
        ],
      ),
    ];
  }

  Widget _freeNote(DateTime? end) => Text(
    end == null
        ? 'NT Garage is free for every garage, with all features. '
              'There is nothing to pay and no card is needed. If this changes, '
              'we will tell you at least 30 days before you need a plan.'
        : 'NT Garage is free for every garage until '
              '${AppDateFormatter.formatDate(end)}, with all features. '
              'There is nothing to pay and no card is needed. After that you '
              'can choose a plan to keep adding records; your data stays '
              'viewable either way.',
    style: AppFonts.body(color: Theme.of(context).hintColor),
  );

  bool get _canCancel {
    if (_isApple) return false;
    // Set active by hand, without a subscription to cancel.
    if (isFreeOffer(_billing) &&
        ((_billing?['provider_subscription_id'] as String?) ?? '').isEmpty) {
      return false;
    }
    // Not `status`: it hides a failed renewal in the free period, and stays
    // active for a cancelled plan until its paid time ends.
    final status = _billing?['subscription_status'] ?? _billing?['status'];
    return status == 'active' || status == 'past_due';
  }

  /// Plan price in rupees from the billing response, or null when the
  /// server has none configured.
  num? _price(String key) {
    final value = _billing?[key];
    return value is num && value > 0 ? value : null;
  }

  Widget _statusCard() {
    final b = _billing ?? {};
    final status = (b['status'] as String?) ?? 'unknown';
    final plan = (b['plan_tier'] as String?) ?? 'trial';
    final trialRaw = b['trial_ends_at'];
    final trialEnds = trialRaw is String ? trialRaw : trialRaw?.toString();
    final free = isFreeOffer(b);
    final accessUntil = DateTime.tryParse(
      (b['access_until'] as String?) ?? '',
    )?.toLocal();
    final ending = accessUntil != null && !free;
    String subtitle = 'Plan: $plan';
    if (ending) {
      subtitle =
          'Full access until ${AppDateFormatter.formatDate(accessUntil)}. '
          'You will not be charged again.';
    } else if (free && _freeUntil == null) {
      subtitle = 'All features, nothing to pay';
    } else if (trialEnds != null &&
        trialEnds.isNotEmpty &&
        trialEnds != 'null' &&
        status == 'trialing') {
      final end = DateTime.tryParse(trialEnds)?.toLocal();
      if (end != null) {
        final left = AppDateFormatter.daysUntil(end);
        if (left < 0) {
          subtitle = 'Trial expired on ${AppDateFormatter.formatDate(end)}';
        } else if (left == 0) {
          subtitle = 'Trial ends today';
        } else {
          subtitle =
              '${free ? 'Free until' : 'Trial ends'} ${AppDateFormatter.formatDate(end)}'
              ' ($left day${left == 1 ? '' : 's'} left)';
        }
      }
    }
    Color dot = Colors.green;
    if (ending || (status == 'trialing' && !free)) dot = Colors.orange;
    if (status == 'past_due' ||
        status == 'cancelled' ||
        status == 'suspended') {
      dot = Colors.red;
    }
    return Card(
      child: ListTile(
        leading: Icon(Icons.circle, color: dot, size: 14),
        title: Text(
          'Status: ${free
              ? 'Free'
              : ending
              ? 'Cancelled'
              : subscriptionStatusLabel(status)}',
          style: AppFonts.body(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(subtitle),
      ),
    );
  }

  Widget _planTile(
    String title,
    String subtitle,
    String plan,
    IconData icon, {
    num? price,
    required String per,
  }) {
    return _PlanActionCard(
      icon: icon,
      title: title,
      subtitle: price == null
          ? subtitle
          : '${CurrencyFormatter.format(price.toDouble())} / $per · $subtitle',
      onSubscribe: () => _checkout(plan),
    );
  }
}

/// Plan row that never overflows on narrow widths (ListTile+FilledButton did).
class _PlanActionCard extends StatelessWidget {
  const _PlanActionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onSubscribe,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onSubscribe;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Icon(icon),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppFonts.body(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: AppFonts.body(
                      fontSize: AppText.label,
                      color: Theme.of(context).hintColor,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            FilledButton(
              onPressed: onSubscribe,
              // Finite min width: the theme's full-width minimumSize breaks
              // layout inside a Row.
              style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
              child: const Text('Subscribe'),
            ),
          ],
        ),
      ),
    );
  }
}
