import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n.dart';
import '../../core/theme/tokens.dart';
import '../../crypto/journal_crypto.dart';
import '../../state/session_controller.dart';
import '../../widgets/brand_header.dart';

/// Shown once, right after a recovery code is created (first sign-in, a new
/// code from Settings, or a fresh vault). Saving it is hard to skip: the
/// person ticks a box and types the code's last four characters
/// (web: components/recovery-code-saver.tsx).
class RecoveryCodeScreen extends StatefulWidget {
  const RecoveryCodeScreen({super.key, required this.code});

  final String code;

  @override
  State<RecoveryCodeScreen> createState() => _RecoveryCodeScreenState();
}

class _RecoveryCodeScreenState extends State<RecoveryCodeScreen> {
  final _lastFour = TextEditingController();
  bool _copied = false;
  bool _saved = false;

  @override
  void dispose() {
    _lastFour.dispose();
    super.dispose();
  }

  String get _raw => normalizeRecoveryCode(widget.code);
  bool get _lastFourMatches => _lastFour.text.trim().length == 4 && _raw.endsWith(_lastFour.text.trim());

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final typed = _lastFour.text.trim().length == 4;
    return FormPage(
      children: [
        BrandHeader(
          title: context.t('Save your recovery code'),
          subtitle: context.t(
            'If you forget your password, this code is the only way to open your journals. Pin & Paper never stores it and cannot show it again.',
          ),
        ),
        const SizedBox(height: Space.s3),
        Container(
          key: const ValueKey('recovery-code'),
          padding: const EdgeInsets.all(Space.s2),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(Radii.card),
            border: Border.all(color: theme.colorScheme.primary, width: 2),
          ),
          child: SelectableText(
            formatRecoveryCode(widget.code),
            style: theme.textTheme.titleMedium?.copyWith(fontFamily: 'monospace', letterSpacing: .5, height: 1.6),
          ),
        ),
        const SizedBox(height: Space.s2),
        OutlinedButton.icon(
          key: const ValueKey('recovery-copy'),
          icon: Icon(_copied ? Icons.check : Icons.copy_rounded),
          label: Text(context.t(_copied ? 'Copied' : 'Copy code')),
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: _raw));
            if (mounted) setState(() => _copied = true);
          },
        ),
        const SizedBox(height: Space.s1),
        Text(
          context.t(
            'Good places: a password manager, or written down and kept at home. Avoid keeping it only on this phone.',
          ),
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: Space.s2),
        CheckboxListTile(
          key: const ValueKey('recovery-saved'),
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: _saved,
          onChanged: (v) => setState(() => _saved = v ?? false),
          title: Text(
            context.t('I saved my recovery code somewhere safe outside this phone.'),
            style: theme.textTheme.bodyMedium,
          ),
        ),
        TextField(
          key: const ValueKey('recovery-last-four'),
          controller: _lastFour,
          maxLength: 4,
          autocorrect: false,
          enableSuggestions: false,
          decoration: InputDecoration(
            labelText: context.t('Type the last 4 characters of the code'),
            errorText: typed && !_lastFourMatches
                ? context.t('Those characters do not match the end of the code.')
                : null,
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: Space.s2),
        FilledButton(
          key: const ValueKey('recovery-continue'),
          onPressed: _saved && _lastFourMatches ? SessionScope.read(context).acknowledgeRecoveryCode : null,
          child: Text(context.t('I saved it — continue')),
        ),
      ],
    );
  }
}
