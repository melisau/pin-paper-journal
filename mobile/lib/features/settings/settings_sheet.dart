import 'package:material_ui/material_ui.dart';

import '../../core/l10n.dart';
import '../../core/theme/tokens.dart';
import '../../state/session_controller.dart';

Future<void> showSettingsSheet(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _SettingsSheet(),
    );

class _SettingsSheet extends StatelessWidget {
  const _SettingsSheet();

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final theme = Theme.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Space.s3, 0, Space.s3, Space.s3),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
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
        ]),
      ),
    );
  }
}
