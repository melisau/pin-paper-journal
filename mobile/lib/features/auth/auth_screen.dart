import 'package:material_ui/material_ui.dart';

import '../../core/l10n.dart';
import '../../core/theme/tokens.dart';
import '../../state/session_controller.dart';
import '../../widgets/brand_header.dart';
import 'recover_screen.dart';

final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

String? validateEmail(BuildContext context, String? value) =>
    _emailPattern.hasMatch(value?.trim() ?? '') ? null : context.t('Enter a valid email address.');

String? validatePassword(BuildContext context, String? value) =>
    (value ?? '').length >= 8 ? null : context.t('Use at least 8 characters.');

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, this.initialSignup = false});

  /// Opens on "Create account" (chosen at the end of the intro).
  final bool initialSignup;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  late bool _signup = widget.initialSignup;
  bool _busy = false;
  bool _obscure = true;
  String? _message;
  bool _messageIsError = true;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    final session = SessionScope.read(context);
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      if (_signup) {
        await session.signUp(_email.text, _password.text);
        if (!mounted) return;
        setState(() {
          _message = context.t('Check your email to confirm your account.');
          _messageIsError = false;
          _signup = false;
        });
      } else {
        await session.signIn(_email.text, _password.text);
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _message = friendlyError(context, error);
          _messageIsError = true;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Sends the reset email; its link opens the web recovery page.
  Future<void> _forgotPassword() async {
    if (validateEmail(context, _email.text) != null) {
      setState(() {
        _message = context.t('Enter your email first.');
        _messageIsError = true;
      });
      return;
    }
    setState(() => _busy = true);
    try {
      await SessionScope.read(context).sendPasswordReset(_email.text);
      if (!mounted) return;
      setState(() {
        _message = context.t(
          'If an account exists for this email, a reset link has been sent. Check spam too. Open it in the browser you usually use: it may still hold your journal key. Otherwise you will need your Pin & Paper recovery code.',
        );
        _messageIsError = false;
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _message = friendlyError(context, error);
          _messageIsError = true;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return FormPage(
      children: [
        BrandHeader(
          title: context.t('Your private, encrypted journal'),
          subtitle: context.t('Same account on web and mobile.'),
        ),
        const SizedBox(height: Space.s4),
        SegmentedButton<bool>(
          segments: [
            ButtonSegment(value: false, label: Text(context.t('Sign in'))),
            ButtonSegment(value: true, label: Text(context.t('Create account'))),
          ],
          selected: {_signup},
          showSelectedIcon: false,
          onSelectionChanged: _busy ? null : (value) => setState(() => _signup = value.first),
        ),
        const SizedBox(height: Space.s3),
        Form(
          key: _form,
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _email,
                  decoration: InputDecoration(labelText: context.t('Email'), prefixIcon: const Icon(Icons.mail_outline)),
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  textInputAction: TextInputAction.next,
                  validator: (v) => validateEmail(context, v),
                ),
                const SizedBox(height: Space.s2),
                TextFormField(
                  controller: _password,
                  obscureText: _obscure,
                  decoration: InputDecoration(
                    labelText: context.t('Password'),
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      tooltip: _obscure ? 'Show password' : 'Hide password',
                      icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                      onPressed: () => setState(() => _obscure = !_obscure),
                    ),
                  ),
                  autofillHints: [_signup ? AutofillHints.newPassword : AutofillHints.password],
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => _submit(),
                  validator: (v) => validatePassword(context, v),
                ),
              ],
            ),
          ),
        ),
        if (_message != null) ...[
          const SizedBox(height: Space.s2),
          InlineMessage(text: _message!, isError: _messageIsError),
        ],
        const SizedBox(height: Space.s3),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: _busy
              ? SizedBox.square(
                  dimension: Sizes.iconMd,
                  child: CircularProgressIndicator(strokeWidth: 2, color: theme.colorScheme.onPrimary),
                )
              : Text(context.t(_signup ? 'Create account' : 'Sign in')),
        ),
        const SizedBox(height: Space.s1),
        if (!_signup)
          TextButton(
            key: const ValueKey('forgot-password'),
            onPressed: _busy ? null : _forgotPassword,
            child: Text(context.t('Forgot password?')),
          ),
        TextButton(
          onPressed: _busy
              ? null
              : () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => RecoverScreen(email: _email.text))),
          child: Text(context.t('Use recovery code')),
        ),
      ],
    );
  }
}
