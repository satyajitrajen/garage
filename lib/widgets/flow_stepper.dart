import 'package:flutter/material.dart';

import '../theme/app_fonts.dart';
import '../theme/app_palette.dart';
import '../theme/app_text.dart';

/// One step in a [FlowStepper].
class FlowStep {
  const FlowStep(this.label, this.icon);

  final String label;
  final IconData icon;
}

/// Horizontal progress strip for flows that span more than one step or
/// screen (quick bill, sign-up, password reset, new customer → job card).
/// Done steps show a tick, the current one its icon, upcoming ones are muted.
class FlowStepper extends StatelessWidget {
  const FlowStepper({super.key, required this.steps, required this.current})
    : assert(steps.length > 1, 'A stepper needs at least two steps');

  final List<FlowStep> steps;

  /// Zero-based index of the step the user is on.
  final int current;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final children = <Widget>[];
    for (var i = 0; i < steps.length; i++) {
      if (i > 0) children.add(_line(palette, done: current >= i));
      children.add(_dot(palette, i));
    }
    return Semantics(
      label: 'Step ${current + 1} of ${steps.length}: ${steps[current].label}',
      excludeSemantics: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        color: palette.cardAlt,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        ),
      ),
    );
  }

  Widget _dot(AppPalette palette, int index) {
    final reached = current >= index;
    final isCurrent = current == index;
    final step = steps[index];
    // Tight slot + one-line label: the strip spans the full width, and four
    // steps still fit narrow phones and large text sizes.
    return Expanded(
      flex: 2,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(
            radius: 16,
            backgroundColor: reached ? palette.primary : palette.textMuted,
            child: Icon(
              reached && !isCurrent ? Icons.check_rounded : step.icon,
              size: 16,
              color: palette.onPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            step.label,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: AppFonts.body(
              fontSize: AppText.label,
              fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w500,
              color: reached ? palette.primary : palette.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _line(AppPalette palette, {required bool done}) {
    return Expanded(
      child: Container(
        height: 2,
        margin: const EdgeInsets.only(left: 4, right: 4, top: 15),
        color: done ? palette.primary : palette.textMuted,
      ),
    );
  }
}

/// Sign-up: create the account, then confirm the email address.
const signupSteps = [
  FlowStep('Account', Icons.storefront_rounded),
  FlowStep('Verify email', Icons.mark_email_read_rounded),
];

/// Forgot password: request a code, then choose a new password.
const resetSteps = [
  FlowStep('Get code', Icons.mail_outline_rounded),
  FlowStep('New password', Icons.lock_reset_rounded),
];

/// New customer → job card / estimate (the customer screen is step one).
const newCustomerJobSteps = [
  FlowStep('Customer & vehicle', Icons.person_add_alt_1_rounded),
  FlowStep('Job card', Icons.assignment_rounded),
];
const newCustomerEstimateSteps = [
  FlowStep('Customer & vehicle', Icons.person_add_alt_1_rounded),
  FlowStep('Estimate', Icons.description_rounded),
];

/// A [FlowStepper] sized for `AppBar.bottom`.
PreferredSizeWidget flowStepperBar({
  required List<FlowStep> steps,
  required int current,
}) => PreferredSize(
  preferredSize: const Size.fromHeight(76),
  child: FlowStepper(steps: steps, current: current),
);
