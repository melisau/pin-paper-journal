import 'package:material_ui/material_ui.dart';

import '../../core/l10n.dart';
import '../../core/theme/tokens.dart';
import '../journal/journal_screen.dart';

/// Below the shelf: two actions for the selected journal. Nothing from the
/// journal itself (no title, date or text of a page) is shown here, so the
/// library reveals nothing before the journal is opened.
class LibraryDeck extends StatelessWidget {
  const LibraryDeck({super.key, required this.onStart});

  final void Function(JournalStart start) onStart;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.s3),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FilledButton.icon(
            key: const ValueKey('deck-continue'),
            onPressed: () => onStart(JournalStart.write),
            icon: const Icon(Icons.edit_outlined),
            label: Text(context.t('Continue writing')),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(Sizes.controlLg)),
          ),
          const SizedBox(height: Space.s1_5),
          OutlinedButton.icon(
            key: const ValueKey('deck-vision'),
            onPressed: () => onStart(JournalStart.vision),
            icon: const Icon(Icons.dashboard_customize_outlined),
            label: Text(context.t('Vision board')),
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(Sizes.controlLg)),
          ),
        ]),
      );
}

/// The shelf's empty state, a card in the same slot as the deck.
class FirstJournalCard extends StatelessWidget {
  const FirstJournalCard({super.key, required this.onCreate});

  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(Space.s3),
      child: Container(
        padding: const EdgeInsets.all(Space.s3),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(Radii.card),
          border: Border.all(color: theme.colorScheme.outlineVariant),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.auto_stories_outlined,
              size: Space.s6,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: Space.s2),
            Text(
              context.t('Create your first journal'),
              style: theme.textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: Space.s1),
            Text(
              context.t(
                'Start your first journal. Everything is encrypted on this phone before it is saved.',
              ),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: Space.s3),
            FilledButton.icon(
              onPressed: onCreate,
              icon: const Icon(Icons.add),
              label: Text(context.t('Create journal')),
            ),
          ],
        ),
      ),
    );
  }
}
