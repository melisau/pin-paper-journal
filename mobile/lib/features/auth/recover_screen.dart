import 'package:material_ui/material_ui.dart';

import '../../core/l10n.dart';
import '../../core/theme/tokens.dart';
import '../../state/session_controller.dart';
import '../../widgets/brand_header.dart';
import 'auth_screen.dart';

/// Recovery code → new password, as on the web's recovery form. The person
/// must be able to sign in (current password or an existing session); the
/// recovery code then reconnects the encryption key to the new password.
class RecoverScreen extends StatefulWidget {
  const RecoverScreen({super.key, required this.email});

  final String email;

  @override
  State<RecoverScreen> createState() => _RecoverScreenState();
}

class _RecoverScreenState extends State<RecoverScreen> {
  final _form = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.email);
  final _current = TextEditingController();
  final _code = TextEditingController();
  final _newPassword = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_email, _current, _code, _newPassword]) {
      c.dispose();
    }
    super.dispose();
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
      await session.recover(
        email: _email.text,
        currentPassword: _current.text,
        recoveryCode: _code.text,
        newPassword: _newPassword.text,
      );
      navigator.pop();
    } catch (error) {
      if (mounted) setState(() => _error = friendlyError(context, error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final signedIn = SessionScope.of(context).userId != null;
    return FormPage(
      appBar: AppBar(),
      children: [
        BrandHeader(title: context.t('Use recovery code')),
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
                controller: _code,
                decoration: InputDecoration(labelText: context.t('Recovery code')),
                autocorrect: false,
                enableSuggestions: false,
                validator: (v) => (v ?? '').trim().length < 20 ? context.t('That recovery code does not match this account.') : null,
              ),
              const SizedBox(height: Space.s2),
              TextFormField(
                controller: _newPassword,
                obscureText: true,
                decoration: InputDecoration(labelText: context.t('New password')),
                autofillHints: const [AutofillHints.newPassword],
                validator: (v) => validatePassword(context, v),
              ),
            ],
          ),
        ),
        if (_error != null) ...[const SizedBox(height: Space.s2), InlineMessage(text: _error!)],
        const SizedBox(height: Space.s3),
        FilledButton(onPressed: _busy ? null : _submit, child: Text(context.t('Reset password and unlock'))),
      ],
    );
  }
}
