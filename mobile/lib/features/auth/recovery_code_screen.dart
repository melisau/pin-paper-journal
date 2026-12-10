import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n.dart';
import '../../core/theme/tokens.dart';
import '../../crypto/journal_crypto.dart';
import '../../state/session_controller.dart';
import '../../widgets/brand_header.dart';

/// Hands the recovery code file to the system share sheet (save to Files,
/// Drive, a password manager, mail to self). Tests replace it.
Future<void> Function(String text) shareRecoveryCode = (text) async {
  await SharePlus.instance.share(
    ShareParams(
      files: [
        XFile.fromData(Uint8List.fromList(utf8.encode(text)), mimeType: 'text/plain', name: recoveryCodeFileName),
      ],
      fileNameOverrides: [recoveryCodeFileName],
    ),
  );
};

const recoveryCodeFileName = 'scraply-recovery-code.txt';

/// Same text as the web download (components/recovery-code-saver.tsx).
String recoveryCodeFileText(String code, String? email) => [
  'Scraply recovery code',
  if (email != null && email.isNotEmpty) 'Account: $email',
  '',
  formatRecoveryCode(code),
  '',
  'This code is the only way to open your encrypted journals if you forget your password.',
  'Keep it somewhere safe and private (a password manager, or printed at home).',
  'Scraply never stores it and cannot send it to you again.',
  'To use it: sign-in screen → Forgot password? → open the email link → Recovery code.',
  '',
].join('\n');

/// Shown right after a recovery code is created (first sign-in, a new code
/// from Settings, or a fresh vault). Kept light: one save action (share or
/// copy) enables "I saved it"; "Remind me later" skips for now and the library
/// keeps a reminder (web: components/recovery-code-saver.tsx).
class RecoveryCodeScreen extends StatefulWidget {
  const RecoveryCodeScreen({super.key, required this.code});

  final String code;

  @override
  State<RecoveryCodeScreen> createState() => _RecoveryCodeScreenState();
}

class _RecoveryCodeScreenState extends State<RecoveryCodeScreen> {
  bool _copied = false;
  bool _kept = false;

  String get _raw => normalizeRecoveryCode(widget.code);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final session = SessionScope.of(context);
    return FormPage(
      children: [
        BrandHeader(
          title: context.t('Save your recovery code'),
          subtitle: context.t(
            'Your journals are encrypted so only you can read them. If you ever forget your password, this code lets you back in. Save it once and you are done.',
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
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                key: const ValueKey('recovery-share'),
                icon: const Icon(Icons.ios_share_rounded),
                label: Text(context.t('Save or share')),
                onPressed: () async {
                  await shareRecoveryCode(recoveryCodeFileText(_raw, session.email));
                  if (mounted) setState(() => _kept = true);
                },
              ),
            ),
            const SizedBox(width: Space.s1),
            Expanded(
              child: OutlinedButton.icon(
                key: const ValueKey('recovery-copy'),
                icon: Icon(_copied ? Icons.check : Icons.copy_rounded),
                label: Text(context.t(_copied ? 'Copied' : 'Copy code')),
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: _raw));
                  if (mounted) setState(() => _copied = _kept = true);
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: Space.s1),
        Text(context.t('A password manager or a saved file is enough.'), style: theme.textTheme.bodySmall),
        const SizedBox(height: Space.s3),
        FilledButton(
          key: const ValueKey('recovery-continue'),
          onPressed: _kept ? session.acknowledgeRecoveryCode : null,
          child: Text(context.t('I saved it — continue')),
        ),
        TextButton(
          key: const ValueKey('recovery-later'),
          onPressed: session.postponeRecoveryCode,
          child: Text(context.t('Remind me later')),
        ),
      ],
    );
  }
}
