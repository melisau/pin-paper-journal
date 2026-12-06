import 'package:material_ui/material_ui.dart';

import '../../core/l10n.dart';
import '../../core/theme/tokens.dart';
import '../../state/journal_controller.dart';

/// All pages in a list that can be reordered by dragging, with up and down
/// buttons for people who cannot drag. Returns the id of the page that was
/// open, so the caller can stay on it.
Future<void> showPageOrderSheet(BuildContext context, JournalController journal) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: .75,
        maxChildSize: .95,
        builder: (context, scroll) => _PageOrder(journal: journal, scroll: scroll),
      ),
    );

class _PageOrder extends StatelessWidget {
  const _PageOrder({required this.journal, required this.scroll});

  final JournalController journal;
  final ScrollController scroll;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: journal,
      builder: (context, _) {
        final pages = journal.pages;
        return Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.s3, 0, Space.s3, Space.s1),
            child: Row(children: [
              Expanded(child: Text(context.t('Page order'), style: theme.textTheme.titleLarge)),
              TextButton(onPressed: () => Navigator.pop(context), child: Text(context.t('Done'))),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.s3),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(context.t('Drag a page to move it, or use the arrows.'), style: theme.textTheme.bodySmall),
            ),
          ),
          Expanded(
            child: ReorderableListView.builder(
              key: const ValueKey('page-order-list'),
              scrollController: scroll,
              padding: const EdgeInsets.fromLTRB(Space.s2, Space.s1, Space.s2, Space.s3),
              itemCount: pages.length,
              onReorderItem: (from, to) => journal.movePage(from, to),
              itemBuilder: (context, i) {
                final page = pages[i];
                final title = page.title.trim().isEmpty ? displayPageName(context, page.pageName(i)) : context.t(page.title);
                return ListTile(
                  key: ValueKey('order-${page.id}'),
                  leading: CircleAvatar(
                    radius: 16,
                    backgroundColor: theme.colorScheme.primaryContainer,
                    child: Text('${i + 1}', style: theme.textTheme.labelLarge?.copyWith(color: theme.colorScheme.onPrimaryContainer)),
                  ),
                  title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(displayPageName(context, page.pageName(i)), maxLines: 1, overflow: TextOverflow.ellipsis),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(
                      key: ValueKey('order-up-$i'),
                      tooltip: context.t('Move earlier'),
                      icon: const Icon(Icons.arrow_upward),
                      onPressed: i > 0 ? () => journal.movePage(i, i - 1) : null,
                    ),
                    IconButton(
                      key: ValueKey('order-down-$i'),
                      tooltip: context.t('Move later'),
                      icon: const Icon(Icons.arrow_downward),
                      onPressed: i < pages.length - 1 ? () => journal.movePage(i, i + 1) : null,
                    ),
                    const SizedBox(width: Space.s4),
                  ]),
                );
              },
            ),
          ),
        ]);
      },
    );
  }
}
