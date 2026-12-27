import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../data/api/api_exception.dart';
import '../../providers/auth_provider.dart';
import '../../theme/app_fonts.dart';
import '../../theme/app_palette.dart';
import '../../theme/app_text.dart';
import '../../utils/error_message.dart';
import '../../widgets/form_surfaces.dart';

/// Confirms and schedules account deletion (App Store guideline 5.1.1(v)).
/// The user must enter their password and type DELETE; the account is then
/// deleted after a 7-day grace period and this device is signed out.
Future<void> showDeleteAccountDialog(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  final at = await pushFormPage<DateTime>(
    context,
    const _DeleteAccountDialog(),
  );
  if (at != null) {
    navigator.popUntil((r) => r.isFirst);
    messenger.showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 8),
        content: Text(
          'Your account will be deleted on ${DateFormat('d MMM y').format(at)}. '
          'Sign in before then to cancel.',
        ),
      ),
    );
  }
}

class _DeleteAccountDialog extends StatefulWidget {
  const _DeleteAccountDialog();

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _error;

  bool get _confirmed => _confirm.text.trim() == 'DELETE';

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    if (!_confirmed) return;
    if (_password.text.isEmpty) {
      setState(() => _error = 'Enter your password to confirm');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final at = await context.read<AuthProvider>().deleteAccount(
        _password.text,
      );
      if (mounted) Navigator.pop(context, at);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = errorMessage(e);
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'Could not request deletion. Please try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final garage = context.read<AuthProvider>().currentMembership?.garageName;
    Widget point(IconData icon, String text) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: palette.textSecondary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: AppFonts.body(fontSize: AppText.caption, height: 1.4),
            ),
          ),
        ],
      ),
    );
    // Full page (was a long popup): what happens, then password + DELETE,
    // with the red action pinned at the bottom.
    return PopScope(
      canPop: !_busy,
      child: FormPage(
        title: 'Delete account',
        actionLabel: 'Delete my account',
        actionIcon: Icons.delete_forever_rounded,
        busy: _busy,
        onAction: _confirmed ? _delete : null,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: palette.absent.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: palette.absent.withValues(alpha: 0.3)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.warning_amber_rounded, color: palette.absent),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Your account is deleted 7 days from now. Until then you '
                    'can sign in and cancel; after that it cannot be undone.',
                    style: AppFonts.body(
                      fontSize: AppText.caption,
                      fontWeight: FontWeight.w600,
                      color: palette.absent,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          FormSection(
            title: 'What happens',
            children: [
              point(
                Icons.store_mall_directory_outlined,
                'Garages you are the only owner of'
                '${garage == null ? '' : ' (such as $garage)'} are deleted '
                'with all their job cards, bills, customers, expenses and '
                'staff records. Your team loses access to them.',
              ),
              point(
                Icons.group_outlined,
                'Garages that have another owner keep running without you, '
                'and so does their subscription.',
              ),
              point(
                Icons.credit_card_off_outlined,
                'If you pay online for a garage that is deleted, that '
                'subscription is cancelled when you ask for deletion. It does '
                'not restart if you change your mind, but you keep the days '
                'you paid for.',
              ),
              point(
                Icons.apple,
                'If you subscribed through the App Store, cancel it in your '
                'Apple ID settings; deleting the account does not stop Apple '
                'billing.',
              ),
            ],
          ),
          FormSection(
            title: 'Confirm',
            children: [
              TextField(
                controller: _password,
                obscureText: true,
                enabled: !_busy,
                autofillHints: const [AutofillHints.password],
                decoration: InputDecoration(
                  labelText: 'Password',
                  prefixIcon: const Icon(Icons.lock_outline_rounded),
                  errorText: _error,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _confirm,
                enabled: !_busy,
                autocorrect: false,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: 'Type DELETE to confirm',
                  prefixIcon: Icon(Icons.keyboard_rounded),
                ),
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _delete(),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
