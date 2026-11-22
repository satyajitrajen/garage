import 'package:flutter/material.dart';
import 'package:garage_manager/theme/app_fonts.dart';
import 'package:provider/provider.dart';

import '../../data/api/api_exception.dart';
import '../../providers/auth_provider.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_palette.dart';
import '../../theme/app_text.dart';
import '../../utils/app_snack_bar.dart';
import '../../utils/error_message.dart';
import '../../utils/permissions.dart';

/// Paste an invite token (from email link `…/invite?token=`), preview it, then
/// join the garage. Requires a signed-in account whose email matches the invite.
class AcceptInviteScreen extends StatefulWidget {
  const AcceptInviteScreen({super.key, this.initialToken});

  final String? initialToken;

  @override
  State<AcceptInviteScreen> createState() => _AcceptInviteScreenState();
}

class _AcceptInviteScreenState extends State<AcceptInviteScreen> {
  final _token = TextEditingController();
  Map<String, dynamic>? _preview;
  bool _lookingUp = false;
  bool _accepting = false;
  String? _lookupError;

  @override
  void initState() {
    super.initState();
    final seed = widget.initialToken?.trim();
    if (seed != null && seed.isNotEmpty) {
      _token.text = seed;
      WidgetsBinding.instance.addPostFrameCallback((_) => _lookup());
    }
  }

  @override
  void dispose() {
    _token.dispose();
    super.dispose();
  }

  /// Pulls the raw token from a pasted URL or bare token string.
  String _normalizedToken(String raw) {
    final t = raw.trim();
    final uri = Uri.tryParse(t);
    if (uri != null && uri.hasQuery) {
      final fromQuery = uri.queryParameters['token'];
      if (fromQuery != null && fromQuery.isNotEmpty) return fromQuery.trim();
    }
    // Path form: …/invite/<token>
    if (uri != null && uri.pathSegments.isNotEmpty) {
      final i = uri.pathSegments.lastIndexOf('invite');
      if (i >= 0 && i + 1 < uri.pathSegments.length) {
        return uri.pathSegments[i + 1].trim();
      }
    }
    return t;
  }

  Future<void> _lookup() async {
    final token = _normalizedToken(_token.text);
    if (token.isEmpty) {
      setState(() {
        _preview = null;
        _lookupError = 'Paste the invite link or token first.';
      });
      return;
    }
    setState(() {
      _lookingUp = true;
      _lookupError = null;
      _preview = null;
    });
    try {
      final preview = await context.read<AuthProvider>().previewInvite(
        token: token,
      );
      if (!mounted) return;
      setState(() {
        _preview = preview;
        _lookingUp = false;
        // Keep the cleaned token in the field so Accept uses the same value.
        _token.text = token;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _lookupError = errorMessage(e);
        _lookingUp = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _lookupError = 'Could not look up this invite.';
        _lookingUp = false;
      });
    }
  }

  Future<void> _accept() async {
    final auth = context.read<AuthProvider>();
    if (!auth.isAuthenticated) {
      showAppSnackBar(
        context,
        'Sign in with the invited email first, then accept.',
        type: SnackBarType.info,
      );
      return;
    }
    final token = _normalizedToken(_token.text);
    if (token.isEmpty) return;
    setState(() => _accepting = true);
    try {
      await auth.acceptInvite(token: token);
      if (!mounted) return;
      showAppSnackBar(context, 'You joined the garage.');
      // Pop back to the shell; AppGate reloads for the new garage id.
      Navigator.of(context).popUntil((r) => r.isFirst);
    } on ApiException catch (e) {
      if (!mounted) return;
      showAppSnackBar(context, errorMessage(e), type: SnackBarType.error);
    } catch (_) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        'Could not accept this invite.',
        type: SnackBarType.error,
      );
    } finally {
      if (mounted) setState(() => _accepting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final auth = context.watch<AuthProvider>();
    final preview = _preview;
    final perms =
        (preview?['permissions'] as List?)?.cast<String>() ?? const [];

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(title: const Text('Accept invite')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: [
          Text(
            'Join a workshop',
            style: AppFonts.body(
              fontSize: AppText.headline,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Paste the invite link from your email. Sign in with the same '
            'email address the invite was sent to.',
            style: AppFonts.body(
              fontSize: AppText.body,
              color: palette.textSecondary,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _token,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _lookup(),
            minLines: 1,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Invite link or token',
              hintText: 'https://…/invite?token=…',
              prefixIcon: Icon(Icons.link_rounded),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: AppDimens.buttonHeight,
            child: OutlinedButton(
              onPressed: _lookingUp ? null : _lookup,
              child: _lookingUp
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Look up invite'),
            ),
          ),
          if (_lookupError != null) ...[
            const SizedBox(height: 12),
            Text(
              _lookupError!,
              style: AppFonts.body(
                color: palette.absent,
                fontSize: AppText.caption,
              ),
            ),
          ],
          if (preview != null) ...[
            const SizedBox(height: 24),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: palette.card,
                borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                border: Border.all(color: palette.border),
                boxShadow: AppDimens.cardShadow(palette.textPrimary),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Invite for',
                    style: AppFonts.body(
                      fontSize: AppText.label,
                      color: palette.textMuted,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    (preview['email'] as String?) ?? '—',
                    style: AppFonts.body(
                      fontSize: AppText.title,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Role: ${(preview['role'] as String?) ?? 'staff'}',
                    style: AppFonts.body(
                      fontSize: AppText.caption,
                      color: palette.textSecondary,
                    ),
                  ),
                  if (perms.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final p in perms)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: palette.cardAlt,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              Permissions.label(p),
                              style: AppFonts.body(
                                fontSize: AppText.micro,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                  if (auth.isAuthenticated) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Signed in as ${auth.user?.email ?? ''}',
                      style: AppFonts.body(
                        fontSize: AppText.label,
                        color: palette.textMuted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: AppDimens.buttonHeight,
              child: FilledButton(
                onPressed: _accepting || !auth.isAuthenticated ? null : _accept,
                child: _accepting
                    ? SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: palette.onPrimary,
                        ),
                      )
                    : Text(
                        auth.isAuthenticated
                            ? 'JOIN WORKSHOP'
                            : 'SIGN IN TO JOIN',
                      ),
              ),
            ),
            if (!auth.isAuthenticated) ...[
              const SizedBox(height: 8),
              Text(
                'Create an account or sign in with the invited email, then '
                'come back here with the same link.',
                style: AppFonts.body(
                  fontSize: AppText.caption,
                  color: palette.textSecondary,
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
