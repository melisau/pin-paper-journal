import 'package:material_ui/material_ui.dart';

import '../../core/l10n.dart';
import '../../core/theme/tokens.dart';
import '../../state/session_controller.dart';

Future<void> showSettingsSheet(BuildContext context) =>
    showModalBottomSheet<void>(context: context, isScrollControlled: true, builder: (_) => const _SettingsSheet());

class _SettingsSheet extends StatelessWidget {
  const _SettingsSheet();

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final theme = Theme.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Space.s3, 0, Space.s3, Space.s3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(context.t('Settings'), style: theme.textTheme.titleLarge),
            if (session.email != null) Text(session.email!, style: theme.textTheme.bodySmall),
            const SizedBox(height: Space.s3),
            Text(context.t('Appearance'), style: theme.textTheme.labelLarge),
            const SizedBox(height: Space.s1),
            SegmentedButton<ThemeMode>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(value: ThemeMode.system, label: Text(context.t('System'))),
                ButtonSegment(value: ThemeMode.light, label: Text(context.t('Light'))),
                ButtonSegment(value: ThemeMode.dark, label: Text(context.t('Dark'))),
              ],
              selected: {session.themeMode},
              onSelectionChanged: (v) => session.setThemeMode(v.first),
            ),
            const SizedBox(height: Space.s3),
            Text(context.t('Language'), style: theme.textTheme.labelLarge),
            const SizedBox(height: Space.s1),
            SegmentedButton<AppLanguage>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: AppLanguage.en, label: Text('English')),
                ButtonSegment(value: AppLanguage.tr, label: Text('Türkçe')),
              ],
              selected: {session.language},
              onSelectionChanged: (v) => session.setLanguage(v.first),
            ),
            const SizedBox(height: Space.s2),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(context.t('High-security mode')),
              subtitle: Text(context.t('Ask for your password every time the app opens.')),
              value: session.highSecurity,
              onChanged: session.setHighSecurity,
            ),
            ListTile(
              key: const ValueKey('recovery-code-settings'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.key_outlined),
              title: Text(context.t('Recovery code')),
              subtitle: Text(context.t('Create a new code. The old one stops working.')),
              onTap: () => showNewRecoveryCodeDialog(context),
            ),
            const Divider(),
            const SizedBox(height: Space.s1),
            OutlinedButton.icon(
              icon: const Icon(Icons.logout),
              label: Text(context.t('Sign out')),
              onPressed: () {
                Navigator.pop(context);
                session.signOut();
              },
            ),
            TextButton.icon(
              key: const ValueKey('delete-account'),
              style: TextButton.styleFrom(foregroundColor: theme.colorScheme.error),
              icon: const Icon(Icons.delete_forever_outlined),
              label: Text(context.t('Delete account')),
              onPressed: () async {
                final deleted = await showDialog<bool>(context: context, builder: (_) => const _DeleteAccountDialog());
                if (deleted == true && context.mounted) Navigator.pop(context);
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// Asks for the password, then replaces the recovery code. The app then shows
/// the new code on the save screen (web: /account/recovery-code).
Future<void> showNewRecoveryCodeDialog(BuildContext context) async {
  final created = await showDialog<bool>(context: context, builder: (_) => const _NewRecoveryCodeDialog());
  if (created == true && context.mounted) Navigator.of(context).popUntil((route) => route.isFirst);
}

class _NewRecoveryCodeDialog extends StatefulWidget {
  const _NewRecoveryCodeDialog();

  @override
  State<_NewRecoveryCodeDialog> createState() => _NewRecoveryCodeDialogState();
}

class _NewRecoveryCodeDialogState extends State<_NewRecoveryCodeDialog> {
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final session = SessionScope.read(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await session.rotateRecoveryCode(_password.text);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = friendlyError(context, e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(context.t('Recovery code')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              context.t(
                'Your recovery code is never stored, so it cannot be shown again. You can create a new one at any time: the old code stops working, and your journals stay as they are.',
              ),
            ),
            const SizedBox(height: Space.s2),
            TextField(
              key: const ValueKey('recovery-password'),
              controller: _password,
              obscureText: true,
              enabled: !_busy,
              autofillHints: const [AutofillHints.password],
              decoration: InputDecoration(labelText: context.t('Password')),
              onChanged: (_) => setState(() {}),
            ),
            if (_error != null) ...[
              const SizedBox(height: Space.s1),
              Text(
                _error!,
                key: const ValueKey('recovery-error'),
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context, false), child: Text(context.t('Cancel'))),
        FilledButton(
          key: const ValueKey('recovery-submit'),
          onPressed: _busy || _password.text.isEmpty ? null : _create,
          child: Text(context.t(_busy ? 'Creating…' : 'Create a new recovery code')),
        ),
      ],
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
  bool _confirmed = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    final session = SessionScope.read(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await session.deleteAccount(_password.text);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = friendlyError(context, e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(context.t('Delete your account')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              context.t(
                'This permanently deletes your account, every journal, every page and every photo stored in Pin & Paper. It cannot be undone and we cannot recover it for you.',
              ),
            ),
            const SizedBox(height: Space.s2),
            TextField(
              key: const ValueKey('delete-password'),
              controller: _password,
              obscureText: true,
              enabled: !_busy,
              autofillHints: const [AutofillHints.password],
              decoration: InputDecoration(labelText: context.t('Password')),
              onChanged: (_) => setState(() {}),
            ),
            CheckboxListTile(
              key: const ValueKey('delete-confirm'),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _confirmed,
              onChanged: _busy ? null : (v) => setState(() => _confirmed = v ?? false),
              title: Text(
                context.t('I understand that this permanently deletes everything and cannot be undone.'),
                style: theme.textTheme.bodySmall,
              ),
            ),
            if (_error != null)
              Text(
                _error!,
                key: const ValueKey('delete-error'),
                style: TextStyle(color: theme.colorScheme.error),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context, false), child: Text(context.t('Cancel'))),
        FilledButton(
          key: const ValueKey('delete-submit'),
          style: FilledButton.styleFrom(
            backgroundColor: theme.colorScheme.error,
            foregroundColor: theme.colorScheme.onError,
          ),
          onPressed: _busy || !_confirmed || _password.text.isEmpty ? null : _delete,
          child: Text(context.t(_busy ? 'Deleting…' : 'Delete my account permanently')),
        ),
      ],
    );
  }
}
