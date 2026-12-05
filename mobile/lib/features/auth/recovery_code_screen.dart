import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n.dart';
import '../../core/theme/tokens.dart';
import '../../state/session_controller.dart';
import '../../widgets/brand_header.dart';

/// Shown once, right after the account's encryption key is created.
class RecoveryCodeScreen extends StatefulWidget {
  const RecoveryCodeScreen({super.key, required this.code});

  final String code;

  @override
  State<RecoveryCodeScreen> createState() => _RecoveryCodeScreenState();
}

class _RecoveryCodeScreenState extends State<RecoveryCodeScreen> {
  bool _copied = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return FormPage(
      children: [
        BrandHeader(
          title: context.t('Save your recovery code'),
          subtitle: context.t('This code is the only way to open your journals if you forget your password. We cannot show it again.'),
        ),
        const SizedBox(height: Space.s3),
        Container(
          padding: const EdgeInsets.all(Space.s2),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(Radii.card),
          ),
          child: SelectableText(
            widget.code,
            style: theme.textTheme.titleMedium?.copyWith(fontFamily: 'monospace', letterSpacing: .5),
          ),
        ),
        const SizedBox(height: Space.s2),
        OutlinedButton.icon(
          icon: Icon(_copied ? Icons.check : Icons.copy_rounded),
          label: Text(context.t(_copied ? 'Copied' : 'Copy')),
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: widget.code));
            if (mounted) setState(() => _copied = true);
          },
        ),
        const SizedBox(height: Space.s1_5),
        FilledButton(
          onPressed: SessionScope.read(context).acknowledgeRecoveryCode,
          child: Text(context.t('I saved it')),
        ),
      ],
    );
  }
}
