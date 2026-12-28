import 'package:flutter/material.dart';
import 'package:garage_manager/theme/app_fonts.dart';
import 'package:provider/provider.dart';

import '../../data/api/api_exception.dart';
import '../../providers/auth_provider.dart';
import '../../theme/app_palette.dart';
import '../../theme/app_text.dart';
import '../../utils/app_snack_bar.dart';
import '../../utils/error_message.dart';
import '../../widgets/premium_widgets.dart';
import '../auth/verify_email_screen.dart';
import 'delete_account_dialog.dart';

/// The signed-in user's own account: display name, password, and sign out.
/// Garage details live in Garage settings; this is about the person.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _nameForm = GlobalKey<FormState>();
  final _passwordForm = GlobalKey<FormState>();
  late final TextEditingController _name;
  final _current = TextEditingController();
  final _new = TextEditingController();
  final _confirm = TextEditingController();
  bool _savingName = false;
  bool _savingPassword = false;
  bool _obscure = true;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(
      text: context.read<AuthProvider>().user?.name ?? '',
    );
  }

  @override
  void dispose() {
    _name.dispose();
    _current.dispose();
    _new.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _saveName() async {
    if (!(_nameForm.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    setState(() => _savingName = true);
    try {
      await context.read<AuthProvider>().updateName(_name.text.trim());
      if (!mounted) return;
      showAppSnackBar(context, 'Name updated.');
    } on ApiException catch (e) {
      if (!mounted) return;
      showAppSnackBar(context, errorMessage(e), type: SnackBarType.error);
    } finally {
      if (mounted) setState(() => _savingName = false);
    }
  }

  Future<void> _changePassword() async {
    if (!(_passwordForm.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    setState(() => _savingPassword = true);
    try {
      await context.read<AuthProvider>().changePassword(
        currentPassword: _current.text,
        newPassword: _new.text,
      );
      if (!mounted) return;
      _current.clear();
      _new.clear();
      _confirm.clear();
      showAppSnackBar(
        context,
        'Password changed. Other devices have been signed out.',
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      showAppSnackBar(context, errorMessage(e), type: SnackBarType.error);
    } finally {
      if (mounted) setState(() => _savingPassword = false);
    }
  }

  Future<void> _signOut() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text(
          'You can sign back in with your email and password.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    Navigator.of(context).popUntil((r) => r.isFirst);
    await context.read<AuthProvider>().logout();
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final palette = context.palette;
    final user = auth.user;
    final m = auth.currentMembership;
    final name = user?.name.trim() ?? '';
    final parts = name.split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    final initials = parts.isEmpty
        ? '?'
        : parts.length == 1
        ? parts.first[0].toUpperCase()
        : '${parts.first[0]}${parts.last[0]}'.toUpperCase();
    final role = m == null
        ? null
        : '${m.role[0].toUpperCase()}${m.role.substring(1)}';
    final nameChanged = _name.text.trim() != name;

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        centerTitle: false,
        titleSpacing: 0,
        title: Text(
          'Profile',
          style: AppFonts.display(
            fontSize: AppText.headline,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          // Who you are: initials, name, email, and role in this garage.
          PremiumCard(
            child: Row(
              children: [
                CircleAvatar(
                  radius: 28,
                  backgroundColor: palette.primary.withValues(alpha: 0.10),
                  child: Text(
                    initials,
                    style: AppFonts.display(
                      fontSize: AppText.headline,
                      fontWeight: FontWeight.w700,
                      color: palette.primary,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name.isEmpty ? 'Your profile' : name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppFonts.display(
                          fontSize: AppText.headline,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              user?.email ?? '',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppFonts.body(
                                fontSize: AppText.caption,
                                color: palette.textSecondary,
                              ),
                            ),
                          ),
                          if (auth.isEmailVerified) ...[
                            const SizedBox(width: 4),
                            Icon(
                              Icons.verified_rounded,
                              size: 14,
                              color: palette.paid,
                              semanticLabel: 'Email verified',
                            ),
                          ],
                        ],
                      ),
                      if (m != null) ...[
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: palette.primary.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                role!,
                                style: AppFonts.body(
                                  fontSize: AppText.label,
                                  fontWeight: FontWeight.w700,
                                  color: palette.primary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                m.garageName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppFonts.body(
                                  fontSize: AppText.label,
                                  fontWeight: FontWeight.w600,
                                  color: palette.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          // Optional: verify any time from here.
          if (!auth.isEmailVerified) ...[
            const SizedBox(height: 12),
            Material(
              color: palette.pending.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => VerifyEmailScreen(email: user?.email),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.mark_email_unread_outlined,
                        size: 20,
                        color: palette.pending,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Email not verified',
                              style: AppFonts.body(
                                fontSize: AppText.body,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              'Verify it so you can reset your password if you forget it.',
                              style: AppFonts.body(
                                fontSize: AppText.label,
                                color: palette.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        'Verify',
                        style: AppFonts.body(
                          fontSize: AppText.caption,
                          fontWeight: FontWeight.w700,
                          color: palette.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 20),

          _sectionLabel('Personal details', palette),
          PremiumCard(
            child: Form(
              key: _nameForm,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    controller: _name,
                    textCapitalization: TextCapitalization.words,
                    autocorrect: false,
                    textInputAction: TextInputAction.done,
                    maxLength: _maxName,
                    onChanged: (_) => setState(() {}),
                    onFieldSubmitted: (_) => _saveName(),
                    decoration: const InputDecoration(
                      labelText: 'Full name',
                      prefixIcon: Icon(Icons.person_outline_rounded),
                      counterText: '',
                    ),
                    validator: (v) {
                      final t = (v ?? '').trim();
                      if (t.isEmpty) return 'Name is required';
                      if (t.length > _maxName) {
                        return 'Keep it under $_maxName characters';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  // Only enabled once the name actually changed.
                  _primaryButton(
                    label: 'Save name',
                    busy: _savingName,
                    onPressed: nameChanged ? _saveName : null,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),

          _sectionLabel('Password', palette),
          PremiumCard(
            child: Form(
              key: _passwordForm,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _passwordField(
                    _current,
                    'Current password',
                    validator: (v) => (v ?? '').isEmpty
                        ? 'Enter your current password'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  _passwordField(
                    _new,
                    'New password',
                    helper: 'At least 8 characters',
                    validator: (v) => (v ?? '').length < 8
                        ? 'Use at least 8 characters'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  _passwordField(
                    _confirm,
                    'Confirm new password',
                    validator: (v) =>
                        v != _new.text ? 'Passwords do not match' : null,
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        size: 14,
                        color: palette.textMuted,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Other devices are signed out after a change.',
                          style: AppFonts.body(
                            fontSize: AppText.label,
                            color: palette.textMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _primaryButton(
                    label: 'Update password',
                    busy: _savingPassword,
                    onPressed: _changePassword,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),

          _sectionLabel('Account', palette),
          PremiumCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                _accountRow(
                  icon: Icons.logout_rounded,
                  title: 'Sign out',
                  subtitle: 'Sign out of NT Garage on this device',
                  color: palette.textPrimary,
                  onTap: _signOut,
                  palette: palette,
                ),
                Divider(height: 1, indent: 60, color: palette.divider),
                _accountRow(
                  icon: Icons.delete_outline_rounded,
                  title: 'Delete account',
                  subtitle: 'Permanently remove your account',
                  color: palette.absent,
                  onTap: () => showDeleteAccountDialog(context),
                  palette: palette,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static const int _maxName = 100;

  Widget _sectionLabel(String text, AppPalette palette) => Padding(
    padding: const EdgeInsets.only(left: 4, bottom: 8),
    child: Text(
      text,
      style: AppFonts.body(
        fontSize: AppText.caption,
        fontWeight: FontWeight.w700,
        color: palette.textSecondary,
        letterSpacing: 0.2,
      ),
    ),
  );

  Widget _primaryButton({
    required String label,
    required bool busy,
    required VoidCallback? onPressed,
  }) {
    return FilledButton(
      onPressed: busy ? null : onPressed,
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      child: busy
          ? const SizedBox(
              height: 20,
              width: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
          : Text(label),
    );
  }

  Widget _accountRow({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required VoidCallback onTap,
    required AppPalette palette,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 18, color: color),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppFonts.body(
                      fontSize: AppText.body,
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: AppFonts.body(
                      fontSize: AppText.label,
                      color: palette.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: palette.textMuted),
          ],
        ),
      ),
    );
  }

  Widget _passwordField(
    TextEditingController c,
    String label, {
    String? helper,
    required String? Function(String?) validator,
  }) {
    return TextFormField(
      controller: c,
      obscureText: _obscure,
      autofillHints: const [AutofillHints.password],
      decoration: InputDecoration(
        labelText: label,
        helperText: helper,
        prefixIcon: const Icon(Icons.lock_outline_rounded),
        suffixIcon: IconButton(
          tooltip: _obscure ? 'Show password' : 'Hide password',
          icon: Icon(
            _obscure
                ? Icons.visibility_outlined
                : Icons.visibility_off_outlined,
          ),
          onPressed: () => setState(() => _obscure = !_obscure),
        ),
      ),
      validator: validator,
    );
  }
}
