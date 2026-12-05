import 'package:material_ui/material_ui.dart';

import '../../core/l10n.dart';
import '../../core/theme/tokens.dart';
import '../../state/session_controller.dart';
import '../../widgets/brand_header.dart';
import 'recover_screen.dart';

/// Signed in, but the encryption key is not on this device (high-security
/// mode, or a fresh install with a remembered session).
class UnlockScreen extends StatefulWidget {
  const UnlockScreen({super.key});

  @override
  State<UnlockScreen> createState() => _UnlockScreenState();
}

class _UnlockScreenState extends State<UnlockScreen> {
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _unlock() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await SessionScope.read(context).unlock(_password.text);
    } catch (error) {
      if (mounted) setState(() => _error = friendlyError(context, error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    return FormPage(
      children: [
        BrandHeader(
          title: context.t('Unlock your journals'),
          subtitle: context.t('Enter your password to open your encryption key on this device.'),
        ),
        const SizedBox(height: Space.s1),
        Text(session.email ?? '', style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: Space.s3),
        TextField(
          controller: _password,
          obscureText: true,
          autofocus: true,
          decoration: InputDecoration(labelText: context.t('Password'), prefixIcon: const Icon(Icons.lock_outline)),
          autofillHints: const [AutofillHints.password],
          onSubmitted: (_) => _unlock(),
        ),
        if (_error != null) ...[const SizedBox(height: Space.s2), InlineMessage(text: _error!)],
        const SizedBox(height: Space.s3),
        FilledButton(onPressed: _busy ? null : _unlock, child: Text(context.t('Unlock'))),
        const SizedBox(height: Space.s1),
        TextButton(
          onPressed: () => Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => RecoverScreen(email: session.email ?? ''))),
          child: Text(context.t('Use recovery code')),
        ),
        TextButton(onPressed: _busy ? null : session.signOut, child: Text(context.t('Sign out'))),
      ],
    );
  }
}
