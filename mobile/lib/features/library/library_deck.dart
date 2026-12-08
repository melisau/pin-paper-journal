import 'package:material_ui/material_ui.dart';

import '../../core/l10n.dart';
import '../../core/theme/tokens.dart';
import '../../data/journal_page.dart';
import '../journal/journal_screen.dart';

/// What the library shows about the selected journal: the page written last.
class LastPage {
  const LastPage({
    required this.id,
    required this.date,
    required this.snippet,
    required this.pageCount,
  });

  final String id;

  /// ISO date (yyyy-MM-dd) of the page, or '' when it has none.
  final String date;
  final String snippet;
  final int pageCount;

  /// The newest page that has something on it, else the last page.
  static LastPage? from(List<JournalPage> pages) {
    if (pages.isEmpty) return null;
    bool filled(JournalPage p) =>
        p.note.trim().isNotEmpty ||
        p.freeTexts.isNotEmpty ||
        p.photos.isNotEmpty ||
        p.stickers.isNotEmpty ||
        p.drawingData != null;
    final page = pages.lastWhere(filled, orElse: () => pages.last);
    final text = page.note.trim().isNotEmpty
        ? page.note
        : page.freeTexts.map((t) => t['text']).whereType<String>().join(' ');
    return LastPage(
      id: page.id,
      date: page.pageDate,
      snippet: (text.trim().isNotEmpty ? text : page.title)
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim(),
      pageCount: pages.length,
    );
  }
}

const _monthsTr = [
  'Ocak',
  'Şubat',
  'Mart',
  'Nisan',
  'Mayıs',
  'Haziran',
  'Temmuz',
  'Ağustos',
  'Eylül',
  'Ekim',
  'Kasım',
  'Aralık',
];
const _monthsEn = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// "7 Aralık" / "December 7"; the raw text when it is not an ISO date.
String formatPageDate(AppLanguage language, String iso) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(iso);
  final month = m == null ? 0 : int.parse(m.group(2)!);
  if (m == null || month < 1 || month > 12) return iso;
  final day = int.parse(m.group(3)!);
  return language == AppLanguage.tr
      ? '$day ${_monthsTr[month - 1]}'
      : '${_monthsEn[month - 1]} $day';
}

/// Below the shelf: a paper card with the last written page, then the quick
/// actions for the selected journal.
class LibraryDeck extends StatelessWidget {
  const LibraryDeck({
    super.key,
    required this.last,
    required this.loading,
    required this.onStart,
  });

  final LastPage? last;
  final bool loading;
  final void Function(JournalStart start, {String? pageId}) onStart;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.s2),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _PaperCard(
            last: last,
            loading: loading,
            onTap: last == null
                ? null
                : () => onStart(JournalStart.write, pageId: last!.id),
          ),
          const SizedBox(height: Space.s2),
          FilledButton.icon(
            key: const ValueKey('deck-continue'),
            onPressed: () => onStart(JournalStart.write, pageId: last?.id),
            icon: const Icon(Icons.edit_outlined),
            label: Text(context.t('Continue writing')),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(Sizes.controlLg),
            ),
          ),
          const SizedBox(height: Space.s1),
          Row(
            children: [
              _Shortcut(
                key: const ValueKey('deck-photo'),
                icon: Icons.add_photo_alternate_outlined,
                label: 'Photo',
                onTap: () => onStart(JournalStart.photo),
              ),
              const SizedBox(width: Space.s1),
              _Shortcut(
                key: const ValueKey('deck-sticker'),
                icon: Icons.emoji_emotions_outlined,
                label: 'Sticker',
                onTap: () => onStart(JournalStart.sticker),
              ),
              const SizedBox(width: Space.s1),
              _Shortcut(
                key: const ValueKey('deck-vision'),
                icon: Icons.dashboard_customize_outlined,
                label: 'Vision board',
                onTap: () => onStart(JournalStart.vision),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PaperCard extends StatelessWidget {
  const _PaperCard({
    required this.last,
    required this.loading,
    required this.onTap,
  });

  final LastPage? last;
  final bool loading;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final language = L10n.of(context);
    final info = last;
    final date = info == null || info.date.isEmpty
        ? ''
        : formatPageDate(language, info.date);
    return Semantics(
      button: onTap != null,
      label: info == null
          ? null
          : '${context.t('Last written')}: $date ${info.snippet}',
      child: Material(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(Radii.card),
        child: InkWell(
          key: const ValueKey('deck-last-page'),
          borderRadius: BorderRadius.circular(Radii.card),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 88),
            padding: const EdgeInsets.all(Space.s2),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(Radii.card),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: info == null
                ? Center(
                    child: loading
                        ? const SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(
                            context.t('Nothing written yet'),
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              context.t('Last written'),
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: scheme.primary,
                                letterSpacing: .8,
                              ),
                            ),
                            const SizedBox(height: Space.half),
                            if (date.isNotEmpty)
                              Text(date, style: theme.textTheme.titleMedium),
                            const SizedBox(height: Space.half),
                            Text(
                              info.snippet,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: Space.s1),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Icon(
                            Icons.chevron_right_rounded,
                            color: scheme.onSurfaceVariant,
                          ),
                          const SizedBox(height: Space.s1),
                          Text(
                            '${info.pageCount} ${context.t('pages')}',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class _Shortcut extends StatelessWidget {
  const _Shortcut({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Expanded(
    child: OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(Sizes.controlLg + Space.s1),
        padding: const EdgeInsets.symmetric(
          horizontal: Space.half,
          vertical: Space.s1,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: Sizes.iconLg),
          const SizedBox(height: 2),
          Text(
            context.t(label),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall,
          ),
        ],
      ),
    ),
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
