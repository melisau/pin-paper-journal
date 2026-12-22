import 'package:material_ui/material_ui.dart';

import '../../core/l10n.dart';
import '../../core/theme/tokens.dart';
import '../../data/page_picture.dart';
import '../../data/page_templates.dart';
import '../../state/journal_controller.dart';

/// "Add area": the page layouts (habit tracker, weekly plan, …) and the
/// little-notes strip, offered as things you add to the page.
Future<void> showAddAreaSheet(BuildContext context, JournalController journal, int index, {required VoidCallback onPicture}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheet) {
        final theme = Theme.of(sheet);
        final current = journal.pages[index].template;
        Widget tile(String key, IconData icon, String title, String hint, bool selected, VoidCallback apply) =>
            ListTile(
              key: ValueKey(key),
              leading: Icon(icon, color: theme.colorScheme.primary),
              title: Text(sheet.t(title)),
              subtitle: Text(sheet.t(hint)),
              trailing: selected ? Icon(Icons.check_circle, color: theme.colorScheme.primary) : null,
              onTap: () {
                apply();
                Navigator.pop(sheet);
              },
            );
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(Space.s1, 0, Space.s1, Space.s2),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.s2),
                child: Text(sheet.t('Add an area to this page'), style: theme.textTheme.titleLarge),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(Space.s2, Space.half, Space.s2, Space.s1),
                child: Text(sheet.t('A page holds one area; a new one replaces the old one.'), style: theme.textTheme.bodySmall),
              ),
              tile('page-picture-area', Icons.photo_size_select_actual_outlined, 'Full-page picture',
                  'One picture from edge to edge, like a cover.', pagePicture(journal.pages[index]) != null, onPicture),
              tile('template-habit', Icons.checklist_rounded, 'Habit tracker', 'Tick off your habits day by day', current == 'habit',
                  () => journal.updatePage(index, (d) => applyTemplate(d, 'habit'))),
              tile('template-mood', Icons.mood_outlined, 'Mood tracker', 'Colour and mark how you feel each day', current == 'mood',
                  () => journal.updatePage(index, (d) => applyTemplate(d, 'mood'))),
              tile('template-weekly', Icons.calendar_view_week_outlined, 'Weekly planner', 'Plan your week day by day', current == 'weekly',
                  () => journal.updatePage(index, (d) => applyTemplate(d, 'weekly'))),
              tile('template-todo', Icons.task_alt_outlined, 'To-do checklist', 'A checklist of things to do', current == 'todo',
                  () => journal.updatePage(index, (d) => applyTemplate(d, 'todo'))),
              tile('template-vision', Icons.auto_awesome_mosaic_outlined, 'Vision board', 'Pin your goals on a board', current == 'vision',
                  () => journal.updatePage(index, (d) => applyTemplate(d, 'vision'))),
              tile('template-joys', Icons.favorite_border, 'Add little notes', 'Short happy notes at the bottom of the page',
                  journal.pages[index].joysVisible, () => journal.updatePage(index, (d) => d['joysVisible'] = true)),
            ]),
          ),
        );
      },
    );
