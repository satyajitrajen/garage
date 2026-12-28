import 'package:flutter/material.dart';
import 'package:garage_manager/theme/app_fonts.dart';
import 'package:provider/provider.dart';

import '../../widgets/form_surfaces.dart';
import '../../data/api/api_exception.dart';
import '../../providers/auth_provider.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_palette.dart';
import '../../theme/app_text.dart';
import '../../utils/app_snack_bar.dart';
import '../../utils/date_formatter.dart';
import '../../utils/error_message.dart';
import '../../utils/permissions.dart';
import '../../widgets/permission_gate.dart';

/// SaaS team management: login identities for this garage (distinct from the
/// workshop staff roster). Invite by email, create a login with password, edit
/// permissions, deactivate, reset password, or remove.
class MembersScreen extends StatefulWidget {
  const MembersScreen({super.key});

  @override
  State<MembersScreen> createState() => _MembersScreenState();
}

class _MembersScreenState extends State<MembersScreen> {
  List<Map<String, dynamic>> _members = [];
  List<Map<String, dynamic>> _invites = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final auth = context.read<AuthProvider>();
    try {
      final members = await auth.fetchMembers();
      final invites = auth.can(Permissions.staffManage)
          ? await auth.fetchInvites()
          : <Map<String, dynamic>>[];
      if (!mounted) return;
      setState(() {
        _members = members;
        _invites = invites;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = errorMessage(e);
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load team.';
        _loading = false;
      });
    }
  }

  Future<void> _showAddMenu() async {
    if (!ensurePermission(context, Permissions.staffManage)) return;
    final choice = await showModalBottomSheet<String>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppDimens.radiusSheet),
        ),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.mail_outline_rounded),
              title: const Text('Invite by email'),
              subtitle: const Text('They accept with a link'),
              onTap: () => Navigator.pop(ctx, 'invite'),
            ),
            ListTile(
              leading: const Icon(Icons.person_add_alt_1_outlined),
              title: const Text('Create login'),
              subtitle: const Text('Set name, email and password now'),
              onTap: () => Navigator.pop(ctx, 'create'),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (choice == 'invite') await _invite();
    if (choice == 'create') await _createMember();
  }

  Future<void> _invite() async {
    final isOwner = context.read<AuthProvider>().isOwner;
    final request = await pushFormPage<_MemberFormResult>(
      context,
      _MemberFormDialog(mode: _MemberFormMode.invite, canInviteOwner: isOwner),
    );
    if (request == null || !mounted) return;
    try {
      await context.read<AuthProvider>().inviteMember(
        email: request.email,
        role: request.role,
        permissions: request.role == 'owner' ? null : request.permissions,
      );
      if (!mounted) return;
      showAppSnackBar(context, 'Invite sent to ${request.email}.');
      await _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      showAppSnackBar(context, errorMessage(e), type: SnackBarType.error);
    }
  }

  Future<void> _createMember() async {
    final request = await pushFormPage<_MemberFormResult>(
      context,
      const _MemberFormDialog(mode: _MemberFormMode.create),
    );
    if (request == null || !mounted) return;
    try {
      await context.read<AuthProvider>().createMember(
        name: request.name!,
        email: request.email,
        password: request.password!,
        permissions: request.permissions,
      );
      if (!mounted) return;
      showAppSnackBar(context, 'Login created for ${request.email}.');
      await _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      showAppSnackBar(context, errorMessage(e), type: SnackBarType.error);
    }
  }

  Future<void> _revoke(Map<String, dynamic> invite) async {
    final email = (invite['email'] as String?) ?? 'this person';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Revoke invite?'),
        content: Text('The invite link sent to $email will stop working.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Revoke'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await context.read<AuthProvider>().revokeInvite(invite['id'] as String);
      if (!mounted) return;
      showAppSnackBar(context, 'Invite revoked.');
      await _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      showAppSnackBar(context, errorMessage(e), type: SnackBarType.error);
    }
  }

  Future<void> _openMember(Map<String, dynamic> member) async {
    final role = (member['role'] as String?) ?? 'staff';
    if (role == 'owner') {
      showAppSnackBar(context, 'The owner account cannot be edited here.');
      return;
    }
    if (!ensurePermission(context, Permissions.staffManage)) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppDimens.radiusSheet),
        ),
      ),
      builder: (ctx) => _MemberActionsSheet(member: member, onChanged: _load),
    );
  }

  Widget _sectionLabel(String text) => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 6),
    child: Text(
      text,
      style: AppFonts.body(
        fontWeight: FontWeight.w700,
        fontSize: AppText.caption,
      ),
    ),
  );

  Widget _memberTile(Map<String, dynamic> m) {
    final palette = context.palette;
    final role = (m['role'] as String?) ?? 'staff';
    final active = (m['is_active'] as bool?) ?? true;
    final perms = (m['permissions'] as List?)?.length ?? 0;
    final name = (m['name'] as String?) ?? '';
    final initial = name.isNotEmpty
        ? String.fromCharCode(name.runes.first).toUpperCase()
        : '?';
    return Material(
      color: palette.card,
      borderRadius: BorderRadius.circular(AppDimens.radiusCard),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppDimens.radiusCard),
        onTap: () => _openMember(m),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppDimens.radiusCard),
            border: Border.all(color: palette.border),
          ),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: active
                    ? palette.primaryLight
                    : palette.cardAlt,
                foregroundColor: active ? palette.primary : palette.textMuted,
                child: Text(
                  initial,
                  style: AppFonts.body(fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name.isNotEmpty ? name : 'Member',
                      style: AppFonts.body(
                        fontWeight: FontWeight.w600,
                        fontSize: AppText.body,
                        color: active ? palette.textPrimary : palette.textMuted,
                      ),
                    ),
                    Text(
                      '${m['email'] ?? ''} · $role · '
                      '$perms permission${perms == 1 ? '' : 's'}'
                      '${active ? '' : ' · deactivated'}',
                      style: AppFonts.body(
                        fontSize: AppText.label,
                        color: palette.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (role == 'owner')
                Icon(Icons.star_rounded, color: palette.pending)
              else
                Icon(Icons.chevron_right_rounded, color: palette.textMuted),
            ],
          ),
        ),
      ),
    );
  }

  Widget _inviteTile(Map<String, dynamic> invite) {
    final palette = context.palette;
    final role = (invite['role'] as String?) ?? 'staff';
    final expires = DateTime.tryParse(
      (invite['expires_at'] as String?) ?? '',
    )?.toLocal();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(AppDimens.radiusCard),
        border: Border.all(color: palette.border),
      ),
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        leading: CircleAvatar(
          backgroundColor: palette.cardAlt,
          child: Icon(Icons.mail_outline_rounded, color: palette.primary),
        ),
        title: Text(
          (invite['email'] as String?) ?? '',
          style: AppFonts.body(
            fontWeight: FontWeight.w600,
            fontSize: AppText.body,
          ),
        ),
        subtitle: Text(
          '$role · pending'
          '${expires == null ? '' : ' · expires ${AppDateFormatter.formatDate(expires)}'}',
        ),
        trailing: IconButton(
          tooltip: 'Revoke invite',
          icon: const Icon(Icons.close_rounded),
          onPressed: () => _revoke(invite),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Team logins')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddMenu,
        icon: const Icon(Icons.person_add_outlined),
        label: const Text('Add'),
      ),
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
              child: _members.isEmpty && _invites.isEmpty
                  ? ListView(
                      children: const [
                        SizedBox(height: 80),
                        Center(child: Text('No team members yet.')),
                      ],
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                      children: [
                        if (_invites.isNotEmpty) ...[
                          _sectionLabel('Pending invites'),
                          for (final invite in _invites) ...[
                            _inviteTile(invite),
                            const SizedBox(height: 8),
                          ],
                          _sectionLabel('Members'),
                        ],
                        for (final member in _members) ...[
                          _memberTile(member),
                          const SizedBox(height: 8),
                        ],
                      ],
                    ),
            ),
    );
  }
}

// ---------------------------------------------------------------------------
// Member actions sheet
// ---------------------------------------------------------------------------

class _MemberActionsSheet extends StatefulWidget {
  const _MemberActionsSheet({required this.member, required this.onChanged});
  final Map<String, dynamic> member;
  final Future<void> Function() onChanged;

  @override
  State<_MemberActionsSheet> createState() => _MemberActionsSheetState();
}

class _MemberActionsSheetState extends State<_MemberActionsSheet> {
  late Set<String> _permissions;
  late bool _active;
  bool _saving = false;

  /// Shown in the sheet itself: a snack bar would be hidden behind it.
  String? _error;

  String get _userId => widget.member['user_id'] as String;
  String get _name => (widget.member['name'] as String?) ?? 'Member';

  @override
  void initState() {
    super.initState();
    _permissions = {
      for (final p in (widget.member['permissions'] as List? ?? const []))
        p as String,
    };
    _active = (widget.member['is_active'] as bool?) ?? true;
  }

  Future<void> _savePermissions() async {
    if (_permissions.isEmpty) {
      setState(() => _error = 'Pick at least one permission');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await context.read<AuthProvider>().updateMember(
        userId: _userId,
        permissions: [
          for (final p in Permissions.all)
            if (_permissions.contains(p)) p,
        ],
      );
      if (!mounted) return;
      showAppSnackBar(context, 'Permissions updated.');
      Navigator.pop(context);
      await widget.onChanged();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = errorMessage(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _toggleActive() async {
    setState(() => _saving = true);
    try {
      await context.read<AuthProvider>().updateMember(
        userId: _userId,
        isActive: !_active,
      );
      if (!mounted) return;
      setState(() => _active = !_active);
      showAppSnackBar(
        context,
        _active ? 'Member reactivated.' : 'Member deactivated.',
      );
      await widget.onChanged();
    } on ApiException catch (e) {
      if (!mounted) return;
      showAppSnackBar(context, errorMessage(e), type: SnackBarType.error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _resetPassword() async {
    if (!context.read<AuthProvider>().isOwner) {
      showAppSnackBar(
        context,
        'Only the owner can reset passwords.',
        type: SnackBarType.error,
      );
      return;
    }
    final password = await showFormSheet<String>(
      context,
      title: 'Reset password',
      subtitle: 'Set a new password for $_name. Share it with them.',
      builder: (_, _) => const _PasswordDialog(),
    );
    if (password == null || !mounted) return;
    setState(() => _saving = true);
    try {
      await context.read<AuthProvider>().updateMember(
        userId: _userId,
        password: password,
      );
      if (!mounted) return;
      showAppSnackBar(context, 'Password reset.');
    } on ApiException catch (e) {
      if (!mounted) return;
      showAppSnackBar(context, errorMessage(e), type: SnackBarType.error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _remove() async {
    if (!context.read<AuthProvider>().isOwner) {
      showAppSnackBar(
        context,
        'Only the owner can remove members.',
        type: SnackBarType.error,
      );
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove member?'),
        content: Text('$_name will lose access to this garage.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _saving = true);
    try {
      await context.read<AuthProvider>().deleteMember(_userId);
      if (!mounted) return;
      showAppSnackBar(context, 'Member removed.');
      Navigator.pop(context);
      await widget.onChanged();
    } on ApiException catch (e) {
      if (!mounted) return;
      showAppSnackBar(context, errorMessage(e), type: SnackBarType.error);
      setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    _name,
                    style: AppFonts.body(
                      fontSize: AppText.title,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            Text(
              (widget.member['email'] as String?) ?? '',
              style: AppFonts.body(
                fontSize: AppText.caption,
                color: palette.textSecondary,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Permissions',
              style: AppFonts.body(
                fontSize: AppText.caption,
                fontWeight: FontWeight.w600,
              ),
            ),
            for (final p in Permissions.all)
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(Permissions.label(p)),
                value: _permissions.contains(p),
                onChanged: _saving
                    ? null
                    : (on) => setState(
                        () => on == true
                            ? _permissions.add(p)
                            : _permissions.remove(p),
                      ),
              ),
            if (_error != null) ...[
              Text(
                _error!,
                style: AppFonts.body(
                  fontSize: AppText.caption,
                  color: palette.absent,
                ),
              ),
              const SizedBox(height: 8),
            ],
            FilledButton(
              onPressed: _saving ? null : _savePermissions,
              child: const Text('Save permissions'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _saving ? null : _toggleActive,
              icon: Icon(
                _active
                    ? Icons.pause_circle_outline
                    : Icons.play_circle_outline,
              ),
              label: Text(_active ? 'Deactivate' : 'Reactivate'),
            ),
            OutlinedButton.icon(
              onPressed: _saving ? null : _resetPassword,
              icon: const Icon(Icons.lock_reset_rounded),
              label: const Text('Reset password'),
            ),
            TextButton.icon(
              onPressed: _saving ? null : _remove,
              icon: Icon(Icons.delete_outline, color: palette.absent),
              label: Text(
                'Remove from garage',
                style: TextStyle(color: palette.absent),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog();

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _password = TextEditingController();
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  void _submit() {
    final p = _password.text;
    if (p.length < 8) {
      setState(() => _error = 'Use at least 8 characters');
      return;
    }
    Navigator.pop(context, p);
  }

  @override
  Widget build(BuildContext context) {
    // Bottom sheet (was a popup): one field and a full-width action.
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _password,
          obscureText: _obscure,
          autofocus: true,
          onChanged: (_) {
            if (_error != null) setState(() => _error = null);
          },
          onSubmitted: (_) => _submit(),
          decoration: InputDecoration(
            labelText: 'New password',
            helperText: 'At least 8 characters',
            errorText: _error,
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
        ),
        const SizedBox(height: 16),
        FormPrimaryButton(label: 'Reset password', onPressed: _submit),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Invite / create forms
// ---------------------------------------------------------------------------

enum _MemberFormMode { invite, create }

class _MemberFormResult {
  const _MemberFormResult({
    required this.email,
    required this.role,
    required this.permissions,
    this.name,
    this.password,
  });
  final String email;
  final String role;
  final List<String> permissions;
  final String? name;
  final String? password;
}

class _MemberFormDialog extends StatefulWidget {
  const _MemberFormDialog({required this.mode, this.canInviteOwner = false});
  final _MemberFormMode mode;
  final bool canInviteOwner;

  @override
  State<_MemberFormDialog> createState() => _MemberFormDialogState();
}

class _MemberFormDialogState extends State<_MemberFormDialog> {
  static final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  final _email = TextEditingController();
  final _name = TextEditingController();
  final _password = TextEditingController();
  String _role = 'staff';
  final Set<String> _permissions = {...Permissions.defaultStaff};
  String? _emailError;
  bool _obscure = true;

  @override
  void dispose() {
    _email.dispose();
    _name.dispose();
    _password.dispose();
    super.dispose();
  }

  void _submit() {
    final email = _email.text.trim();
    if (!_emailPattern.hasMatch(email)) {
      setState(() => _emailError = 'Enter a valid email');
      return;
    }
    if (widget.mode == _MemberFormMode.create) {
      if (_name.text.trim().isEmpty) {
        showAppSnackBar(context, 'Name is required', type: SnackBarType.error);
        return;
      }
      if (_password.text.length < 8) {
        showAppSnackBar(
          context,
          'Password must be at least 8 characters',
          type: SnackBarType.error,
        );
        return;
      }
    }
    if (_role == 'staff' && _permissions.isEmpty) {
      showAppSnackBar(
        context,
        'Pick at least one permission',
        type: SnackBarType.error,
      );
      return;
    }
    Navigator.pop(
      context,
      _MemberFormResult(
        email: email,
        role: widget.mode == _MemberFormMode.create ? 'staff' : _role,
        permissions: [
          for (final p in Permissions.all)
            if (_permissions.contains(p)) p,
        ],
        name: widget.mode == _MemberFormMode.create ? _name.text.trim() : null,
        password: widget.mode == _MemberFormMode.create ? _password.text : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isCreate = widget.mode == _MemberFormMode.create;
    final palette = context.palette;
    final ownerRole = !isCreate && _role == 'owner';
    // Full-screen form (was a cramped popup with a scrolling checklist):
    // details, role and permissions as sections; the action is pinned.
    return FormPage(
      title: isCreate ? 'Create login' : 'Invite member',
      subtitle: isCreate
          ? 'Set their name, email and password now. They can sign in '
                'straight away.'
          : 'They get an email with a link to join this garage.',
      actionLabel: isCreate ? 'Create login' : 'Send invite',
      actionIcon: isCreate
          ? Icons.person_add_alt_1_rounded
          : Icons.send_rounded,
      onAction: _submit,
      children: [
        FormSection(
          title: 'Details',
          children: [
            if (isCreate) ...[
              TextField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                autocorrect: false,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Full name',
                  prefixIcon: Icon(Icons.person_outline_rounded),
                ),
              ),
              const SizedBox(height: 12),
            ],
            TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              textInputAction: isCreate
                  ? TextInputAction.next
                  : TextInputAction.done,
              onChanged: (_) {
                if (_emailError != null) setState(() => _emailError = null);
              },
              decoration: InputDecoration(
                labelText: 'Email',
                prefixIcon: const Icon(Icons.alternate_email_rounded),
                errorText: _emailError,
              ),
            ),
            if (isCreate) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _password,
                obscureText: _obscure,
                decoration: InputDecoration(
                  labelText: 'Password',
                  helperText: 'At least 8 characters',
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
              ),
            ],
          ],
        ),
        if (!isCreate && widget.canInviteOwner)
          FormSection(
            title: 'Role',
            children: [
              SegmentedButton<String>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: 'staff',
                    icon: Icon(Icons.badge_outlined),
                    label: Text('Staff'),
                  ),
                  ButtonSegment(
                    value: 'owner',
                    icon: Icon(Icons.verified_user_outlined),
                    label: Text('Owner'),
                  ),
                ],
                selected: {_role},
                onSelectionChanged: (s) => setState(() => _role = s.first),
              ),
              const SizedBox(height: 8),
              Text(
                ownerRole
                    ? 'Owners get full access, including billing and the team.'
                    : 'Staff only see what you allow below.',
                style: AppFonts.body(
                  fontSize: AppText.label,
                  color: palette.textSecondary,
                ),
              ),
            ],
          ),
        if (!ownerRole)
          FormSection(
            title: 'Can manage',
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${_permissions.length} of ${Permissions.all.length} selected',
                      style: AppFonts.body(
                        fontSize: AppText.label,
                        color: palette.textSecondary,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() {
                      if (_permissions.length == Permissions.all.length) {
                        _permissions.clear();
                      } else {
                        _permissions.addAll(Permissions.all);
                      }
                    }),
                    child: Text(
                      _permissions.length == Permissions.all.length
                          ? 'Clear all'
                          : 'Select all',
                    ),
                  ),
                ],
              ),
              for (final p in Permissions.all)
                SwitchListTile.adaptive(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  // Brand red instead of the iOS default green.
                  activeTrackColor: palette.primary,
                  title: Text(
                    Permissions.label(p),
                    style: AppFonts.body(
                      fontSize: AppText.body,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  value: _permissions.contains(p),
                  onChanged: (on) => setState(
                    () => on ? _permissions.add(p) : _permissions.remove(p),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}
