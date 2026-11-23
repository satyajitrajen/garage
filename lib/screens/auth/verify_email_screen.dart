import 'package:flutter/material.dart';
import 'package:garage_manager/theme/app_fonts.dart';
import 'package:provider/provider.dart';
import '../../widgets/flow_stepper.dart';

import '../../data/api/api_exception.dart';
import '../../providers/auth_provider.dart';
import '../../theme/app_text.dart';
import '../../utils/app_snack_bar.dart';
import '../../utils/error_message.dart';

/// Logged-out email verification: resend the link or confirm a token.
class VerifyEmailScreen extends StatefulWidget {
  const VerifyEmailScreen({super.key, this.email});

  final String? email;

  @override
  State<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends State<VerifyEmailScreen> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _email;
  final _token = TextEditingController();

  @override
  void initState() {
    super.initState();
    _email = TextEditingController(text: widget.email ?? '');
  }

  @override
  void dispose() {
    _email.dispose();
    _token.dispose();
    super.dispose();
  }

  Future<void> _resend() async {
    if (_email.text.trim().isEmpty) {
      showAppSnackBar(
        context,
        'Enter your account email first.',
        type: SnackBarType.error,
      );
      return;
    }
    try {
      await context.read<AuthProvider>().requestVerify(email: _email.text);
      if (!mounted) return;
      showAppSnackBar(context, 'If the email exists, a link was sent.');
    } on ApiException catch (e) {
      if (!mounted) return;
      showAppSnackBar(context, errorMessage(e), type: SnackBarType.error);
    } catch (_) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        'Request failed. Please try again.',
        type: SnackBarType.error,
      );
    }
  }

  Future<void> _confirm() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    try {
      await context.read<AuthProvider>().verify(token: _token.text);
      if (!mounted) return;
      // No pop needed: AppGate re-checks verification on notifyListeners
      // and returns to the main app once this is true.
      showAppSnackBar(context, 'Email verified.');
    } on ApiException catch (e) {
      if (!mounted) return;
      showAppSnackBar(context, errorMessage(e), type: SnackBarType.error);
    } catch (_) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        'Verification failed. Please try again.',
        type: SnackBarType.error,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Verify email'),
        bottom: flowStepperBar(steps: signupSteps, current: 1),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Verify your email',
                      style: AppFonts.body(
                        fontSize: AppText.title,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'We sent a link after registration. Paste the token here or resend the email.',
                      style: AppFonts.body(
                        fontSize: AppText.body,
                        color: Theme.of(context).hintColor,
                      ),
                    ),
                    const SizedBox(height: 20),
                    TextFormField(
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(
                        labelText: 'Email',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.email_outlined),
                      ),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: auth.isBusy ? null : _resend,
                      child: const Text('Resend verification email'),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _token,
                      decoration: const InputDecoration(
                        labelText: 'Verification token',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.mark_email_read_outlined),
                      ),
                      validator: (v) =>
                          (v ?? '').trim().isEmpty ? 'Token is required' : null,
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: auth.isBusy ? null : _confirm,
                      child: const Text('Confirm verification'),
                    ),
                    const SizedBox(height: 12),
                    TextButton(
                      onPressed: () async {
                        // Escape hatch: if verification emails never arrive
                        // (dev mail setup, spam filter), sign out and try
                        // another address from the Login screen.
                        await context.read<AuthProvider>().logout();
                      },
                      child: const Text('Sign out'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
