import 'package:flutter/material.dart';
import 'package:garage_manager/theme/app_fonts.dart';
import 'package:provider/provider.dart';

import '../data/api/api_config.dart';
import '../providers/auth_provider.dart';
import '../screens/billing/billing_screen.dart';
import '../theme/app_palette.dart';
import '../theme/app_text.dart';
import '../utils/date_formatter.dart';

/// SaaS subscription banner for the dashboard. Hidden in mock mode, when the
/// subscription is active, or when billing can't be reached. Trialing shows
/// an amber countdown; expired / past-due / suspended / cancelled show red.
/// Tapping opens the Billing screen.
class SubscriptionBanner extends StatefulWidget {
  /// Full-width strip: only shown when action is needed soon (trial ends in
  /// ≤ [urgentTrialDays] days, expired, or past-due/suspended/cancelled).
  const SubscriptionBanner({super.key}) : compact = false;

  /// Small header pill ("Trial · 14d" / "Renew") that sits next to the bell,
  /// so an ordinary trial doesn't take a full row of the dashboard.
  const SubscriptionBanner.pill({super.key}) : compact = true;

  final bool compact;

  static const int urgentTrialDays = 3;

  /// The end of the free period is announced 30 days ahead, as promised.
  static const int freeNoticeDays = 30;

  @override
  State<SubscriptionBanner> createState() => _SubscriptionBannerState();
}

class _SubscriptionBannerState extends State<SubscriptionBanner> {
  Map<String, dynamic>? _billing;
  String? _garageId;
  bool _seenGarage = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final id = context.read<AuthProvider>().garageId;
    if (_seenGarage && id == _garageId) return;
    _seenGarage = true;
    _garageId = id;
    _billing = null;
    _load();
  }

  Future<void> _load() async {
    if (ApiConfig.useMock) return;
    final garageId = _garageId;
    try {
      final b = await context.read<AuthProvider>().fetchBilling();
      if (!mounted || garageId != _garageId) return;
      setState(() => _billing = b);
    } catch (_) {
      // Silent: banner is advisory, errors surface on the Billing screen.
    }
  }

  @override
  Widget build(BuildContext context) {
    final b = _billing;
    if (b == null) return const SizedBox.shrink();
    final palette = context.palette;
    final status = (b['status'] as String?) ?? 'unknown';
    if (status == 'active') return const SizedBox.shrink();

    final bool urgent = status != 'trialing';
    int? daysLeft;
    if (status == 'trialing') {
      final end = DateTime.tryParse(
        (b['trial_ends_at'] as String?) ?? '',
      )?.toLocal();
      if (end != null) daysLeft = AppDateFormatter.daysUntil(end);
    }
    final open = status == 'trialing' && b['free_open'] == true;
    final free = status == 'trialing' ? freeUntil(b) : null;
    final text = open
        ? 'NT Garage is free. Nothing to pay.'
        : free != null && daysLeft != null && daysLeft >= 0
        ? 'NT Garage is free until ${AppDateFormatter.formatDate(free)}. After that, choose a plan to keep adding records.'
        : urgent
        ? 'Subscription ${subscriptionStatusLabel(status).toLowerCase()} — renew to keep adding records.'
        : daysLeft == null
        ? 'Trial period — subscribe to keep full access.'
        : daysLeft < 0
        ? 'Trial expired — subscribe to keep adding records.'
        : daysLeft == 0
        ? 'Trial ends today — subscribe to keep full access.'
        : 'Trial: $daysLeft day${daysLeft == 1 ? '' : 's'} left.';
    // Palette slots in both themes: urgent (past-due/cancelled/suspended) is
    // red, trial is amber.
    final bg = urgent
        ? palette.absent
        : open || free != null
        ? palette.paid
        : palette.pending;
    void openBilling() => Navigator.of(
      context,
      rootNavigator: true,
    ).push(MaterialPageRoute(builder: (_) => const BillingScreen()));

    final needsAction =
        urgent ||
        (!open &&
            daysLeft != null &&
            daysLeft <=
                (free == null
                    ? SubscriptionBanner.urgentTrialDays
                    : SubscriptionBanner.freeNoticeDays));

    if (widget.compact) {
      final label = open
          ? 'Free'
          : free != null && daysLeft != null && daysLeft >= 0
          ? 'Free till ${AppDateFormatter.formatShortDate(free)}'
          : urgent
          ? 'Renew'
          : daysLeft == null
          ? 'Trial'
          : daysLeft < 0
          ? 'Trial ended'
          : daysLeft == 0
          ? 'Trial · today'
          : 'Trial · ${daysLeft}d';
      return Semantics(
        button: true,
        label: text,
        excludeSemantics: true,
        child: Material(
          color: bg.withValues(alpha: 0.14),
          shape: StadiumBorder(
            side: BorderSide(color: bg.withValues(alpha: 0.5)),
          ),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: openBilling,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    urgent
                        ? Icons.error_outline_rounded
                        : Icons.workspace_premium_rounded,
                    size: 14,
                    color: bg,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    label,
                    style: AppFonts.body(
                      fontSize: AppText.label,
                      fontWeight: FontWeight.w700,
                      color: bg,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    // Plain trial with days to spare: the header pill is enough.
    if (!needsAction) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: openBilling,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                const Icon(
                  Icons.card_membership_rounded,
                  color: Colors.white,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    text,
                    style: AppFonts.body(
                      color: Colors.white,
                      fontSize: AppText.label,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: Colors.white,
                  size: 20,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
