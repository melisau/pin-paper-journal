import 'package:material_ui/material_ui.dart';

import '../../core/l10n.dart';
import '../../core/theme/tokens.dart';
import '../../state/session_controller.dart';
import '../../widgets/brand_header.dart';
import 'auth_screen.dart';

/// "I don't have my recovery code": the old journals can never be opened
/// again, so after an explicit confirmation the account starts over with a
/// new password, an empty encrypted vault and a new recovery code
/// (web: the reset mode of components/recovery-form.tsx).
class ResetVaultScreen extends StatefulWidget {
  const ResetVaultScreen({super.key, required this.email});

  final String email;

  @override
  State<ResetVaultScreen> createState() => _ResetVaultScreenState();
}

class _ResetVaultScreenState extends State<ResetVaultScreen> {
  final _form = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.email);
  final _current = TextEditingController();
  final _newPassword = TextEditingController();
  final _word = TextEditingController();
  bool _understood = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_email, _current, _newPassword, _word]) {
      c.dispose();
    }
    super.dispose();
  }

  bool _wordMatches(BuildContext context) {
    final language = L10n.of(context);
    final typed = _word.text.trim();
    final upper = language == AppLanguage.tr ? typed.replaceAll('i', 'İ').toUpperCase() : typed.toUpperCase();
    return upper == resetConfirmWord(language);
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    final session = SessionScope.read(context);
    final navigator = Navigator.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await session.startFreshVault(email: _email.text, currentPassword: _current.text, newPassword: _newPassword.text);
      navigator.popUntil((route) => route.isFirst);
    } catch (error) {
      if (mounted) setState(() => _error = friendlyError(context, error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final signedIn = SessionScope.of(context).userId != null;
    final word = resetConfirmWord(L10n.of(context));
    final ready = _understood && _wordMatches(context) && !_busy;
    return FormPage(
      appBar: AppBar(),
      children: [
        BrandHeader(title: context.t('Start over without the code')),
        const SizedBox(height: Space.s2),
        Container(
          key: const ValueKey('reset-warning'),
          padding: const EdgeInsets.all(Space.s2),
          decoration: BoxDecoration(
            color: theme.colorScheme.errorContainer,
            borderRadius: BorderRadius.circular(Radii.card),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.warning_amber_rounded, color: theme.colorScheme.onErrorContainer),
                  const SizedBox(width: Space.s1),
                  Expanded(
                    child: Text(
                      context.t(
                        'Without the recovery code, your current journals cannot be opened by anyone, including us.',
                      ),
                      style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.onErrorContainer),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Space.s1),
              Text(
                context.t(
                  'You can keep this account and start again: this permanently deletes every journal, page and photo in it, sets your new password and gives you a new recovery code.',
                ),
                style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onErrorContainer),
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.s3),
        Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!signedIn) ...[
                TextFormField(
                  controller: _email,
                  decoration: InputDecoration(labelText: context.t('Email')),
                  keyboardType: TextInputType.emailAddress,
                  validator: (v) => validateEmail(context, v),
                ),
                const SizedBox(height: Space.s2),
                TextFormField(
                  controller: _current,
                  obscureText: true,
                  decoration: InputDecoration(labelText: context.t('Password')),
                  validator: (v) => (v ?? '').isEmpty ? context.t('Use at least 8 characters.') : null,
                ),
                const SizedBox(height: Space.s2),
              ],
              TextFormField(
                key: const ValueKey('reset-new-password'),
                controller: _newPassword,
                obscureText: true,
                decoration: InputDecoration(labelText: context.t('New password')),
                autofillHints: const [AutofillHints.newPassword],
                validator: (v) => validatePassword(context, v),
              ),
              CheckboxListTile(
                key: const ValueKey('reset-understood'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _understood,
                onChanged: _busy ? null : (v) => setState(() => _understood = v ?? false),
                title: Text(
                  context.t(
                    'I understand that my current journals and photos will be permanently deleted and cannot be recovered.',
                  ),
                  style: theme.textTheme.bodySmall,
                ),
              ),
              TextFormField(
                key: const ValueKey('reset-word'),
                controller: _word,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(labelText: context.t('Type {word} to confirm').replaceAll('{word}', word)),
                onChanged: (_) => setState(() {}),
              ),
            ],
          ),
        ),
        if (_error != null) ...[const SizedBox(height: Space.s2), InlineMessage(text: _error!)],
        const SizedBox(height: Space.s3),
        FilledButton.icon(
          key: const ValueKey('reset-submit'),
          style: FilledButton.styleFrom(
            backgroundColor: theme.colorScheme.error,
            foregroundColor: theme.colorScheme.onError,
          ),
          icon: const Icon(Icons.delete_forever_outlined),
          onPressed: ready ? _submit : null,
          label: Text(context.t(_busy ? 'Starting over…' : 'Delete everything and start over')),
        ),
      ],
    );
  }
}
