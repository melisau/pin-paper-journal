/// Bodies of the habit, mood, weekly and vision board templates. Each one
/// reads and writes the same page fields as components/journal-template.tsx.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/l10n.dart';
import '../../core/theme/tokens.dart';
import '../../data/page_templates.dart';

typedef PageEdit = void Function(void Function(Map<String, dynamic> data) change);

const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

String dayLabel(BuildContext context, String day) => context.t(day == 'Sun' && L10n.of(context) == AppLanguage.tr ? 'Sun day' : day);

/// A grid of day cells (7 per row) that fills the space it is given.
class _DayGrid extends StatelessWidget {
  const _DayGrid({required this.count, required this.scale, required this.cell});

  final int count;
  final double scale;
  final Widget Function(int index, double size) cell;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final gap = 4 * scale;
      final rows = (count / 7).ceil();
      final size = ((box.maxWidth - gap * 6) / 7).clamp(0.0, (box.maxHeight - gap * (rows - 1)) / rows).toDouble();
      return Wrap(spacing: gap, runSpacing: gap, children: [
        for (var i = 0; i < count; i++) SizedBox.square(dimension: size < 8 ? 8 : size, child: cell(i, size)),
      ]);
    });
  }
}

class HabitGrid extends StatelessWidget {
  const HabitGrid({super.key, required this.data, required this.scale, required this.ink, required this.edit, required this.title});

  final Map<String, dynamic> data;
  final double scale;
  final Color ink;
  final PageEdit? edit;
  final String title;

  @override
  Widget build(BuildContext context) => _DayGrid(
        count: habitCells,
        scale: scale,
        cell: (i, size) {
          final done = habitChecked(data, i);
          return Semantics(
            button: edit != null,
            checked: done,
            label: '$title ${context.t('item')} ${i + 1}',
            child: InkWell(
              key: ValueKey('habit-$i'),
              borderRadius: BorderRadius.circular(8 * scale),
              onTap: edit == null ? null : () => edit!((d) => toggleHabit(d, i)),
              child: Container(
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: done ? const Color(0xFF91A58F) : null,
                  borderRadius: BorderRadius.circular(8 * scale),
                  border: Border.all(color: done ? const Color(0xFF6F8A6D) : ink.withValues(alpha: .35)),
                ),
                child: Text('${i + 1}', style: TextStyle(fontSize: 11 * scale * 1.1, color: done ? Colors.white : ink)),
              ),
            ),
          );
        },
      );
}

class MoodTracker extends StatefulWidget {
  const MoodTracker({super.key, required this.data, required this.scale, required this.ink, required this.edit, required this.title});

  final Map<String, dynamic> data;
  final double scale;
  final Color ink;
  final PageEdit? edit;
  final String title;

  @override
  State<MoodTracker> createState() => _MoodTrackerState();
}

class _MoodTrackerState extends State<MoodTracker> {
  var _selected = 0;

  @override
  Widget build(BuildContext context) {
    final scale = widget.scale;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (widget.edit != null)
        Padding(
          padding: EdgeInsets.only(bottom: 6 * scale),
          child: Row(children: [
            for (var i = 0; i < moodMarkers.length; i++)
              Padding(
                padding: EdgeInsets.only(right: 6 * scale),
                child: Semantics(
                  button: true,
                  selected: _selected == i,
                  label: moodMarkers[i].marker.isEmpty ? '${context.t('Use colour')} ${i + 1}' : '${context.t('Use')} ${moodMarkers[i].marker}',
                  child: InkWell(
                    key: ValueKey('mood-marker-$i'),
                    customBorder: const CircleBorder(),
                    onTap: () => setState(() => _selected = i),
                    child: Container(
                      width: 26 * scale + 4,
                      height: 26 * scale + 4,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: moodMarkers[i].color,
                        shape: BoxShape.circle,
                        border: Border.all(color: _selected == i ? widget.ink : Colors.transparent, width: 2),
                      ),
                      child: Text(moodMarkers[i].marker, style: TextStyle(fontSize: 14 * scale)),
                    ),
                  ),
                ),
              ),
          ]),
        ),
      Expanded(
        child: _DayGrid(
          count: moodDays,
          scale: scale,
          cell: (i, size) {
            final entry = moodEntry(widget.data, i);
            return Semantics(
              button: widget.edit != null,
              label: '${widget.title} ${context.t('day')} ${i + 1}',
              child: InkWell(
                key: ValueKey('mood-day-$i'),
                borderRadius: BorderRadius.circular(8 * scale),
                onTap: widget.edit == null
                    ? null
                    : () {
                        final choice = moodMarkers[_selected];
                        final same = entry != null && entry.marker == choice.marker && entry.color == choice.color;
                        widget.edit!((d) => same ? clearMood(d, i) : setMood(d, i, choice));
                      },
                child: Container(
                  decoration: BoxDecoration(
                    color: entry?.color,
                    borderRadius: BorderRadius.circular(8 * scale),
                    border: Border.all(color: widget.ink.withValues(alpha: .3)),
                  ),
                  child: Stack(alignment: Alignment.center, children: [
                    Positioned(top: 1, left: 3, child: Text('${i + 1}', style: TextStyle(fontSize: 8 * scale * 1.1, color: widget.ink.withValues(alpha: .8)))),
                    if (entry != null && entry.marker.isNotEmpty) Text(entry.marker, style: TextStyle(fontSize: 13 * scale * 1.1)),
                  ]),
                ),
              ),
            );
          },
        ),
      ),
    ]);
  }
}

class WeeklyPlan extends StatelessWidget {
  const WeeklyPlan({super.key, required this.data, required this.scale, required this.ink, required this.edit});

  final Map<String, dynamic> data;
  final double scale;
  final Color ink;
  final PageEdit? edit;

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      for (var i = 0; i < weekDays; i++)
        Expanded(
          child: Semantics(
            button: edit != null,
            label: '${dayLabel(context, _days[i])} ${context.t('note')}',
            child: InkWell(
              key: ValueKey('weekly-$i'),
              onTap: edit == null ? null : () => _editNote(context, i),
              child: Container(
                decoration: BoxDecoration(border: Border(bottom: BorderSide(color: ink.withValues(alpha: .2)))),
                child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                  SizedBox(
                    width: 34 * scale * 1.2,
                    child: Text(dayLabel(context, _days[i]), style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13 * scale * 1.1, color: ink)),
                  ),
                  Expanded(
                    child: Text(
                      weeklyNote(data, i).isEmpty ? (edit == null ? '—' : '') : weeklyNote(data, i),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13 * scale * 1.1, color: ink, height: 1.15),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ),
    ]);
  }

  Future<void> _editNote(BuildContext context, int index) async {
    final controller = TextEditingController(text: weeklyNote(data, index));
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheet) => Padding(
        padding: EdgeInsets.fromLTRB(Space.s3, Space.s2, Space.s3, MediaQuery.viewInsetsOf(sheet).bottom + Space.s3),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text(dayLabel(sheet, _days[index]), style: Theme.of(sheet).textTheme.titleLarge)),
            TextButton(onPressed: () => Navigator.pop(sheet), child: Text(sheet.t('Done'))),
          ]),
          TextField(
            key: const ValueKey('weekly-note'),
            controller: controller,
            autofocus: true,
            maxLength: maxWeeklyNoteLength,
            minLines: 2,
            maxLines: 4,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(hintText: sheet.t('Short note…')),
            onChanged: (v) => edit!((d) => setWeeklyNote(d, index, v)),
          ),
        ]),
      ),
    );
    controller.dispose();
  }
}

class VisionGoals extends StatelessWidget {
  const VisionGoals({super.key, required this.data, required this.scale, required this.ink, required this.edit});

  final Map<String, dynamic> data;
  final double scale;
  final Color ink;
  final PageEdit? edit;

  @override
  Widget build(BuildContext context) {
    final goals = visionGoals(data);
    final full = goals.length >= maxVisionGoals;
    if (goals.isEmpty && edit == null) {
      return Text(context.t('No goals yet.'), style: TextStyle(fontSize: 13 * scale * 1.1, color: ink));
    }
    return SingleChildScrollView(
      physics: const NeverScrollableScrollPhysics(),
      child: Wrap(spacing: 5 * scale, runSpacing: 5 * scale, children: [
        for (final goal in goals) _GoalCard(goal: goal, scale: scale, edit: edit),
        if (edit != null)
          ActionChip(
            key: const ValueKey('vision-add'),
            visualDensity: VisualDensity.compact,
            label: Text(context.t(full ? 'Board is full' : 'Add goal'), style: TextStyle(fontSize: 12 * scale * 1.1)),
            avatar: const Icon(Icons.add, size: 16),
            onPressed: full ? null : () => _pickCategory(context),
          ),
      ]),
    );
  }

  Future<void> _pickCategory(BuildContext context) async {
    final category = await showModalBottomSheet<String>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(Space.s3),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(sheet.t('Life area'), style: Theme.of(sheet).textTheme.titleMedium),
            const SizedBox(height: Space.s1),
            Wrap(spacing: Space.s1, children: [
              for (final entry in visionCategories.entries)
                ActionChip(
                  key: ValueKey('vision-area-${entry.key}'),
                  avatar: Text(entry.value.icon),
                  label: Text(sheet.t(entry.value.label)),
                  onPressed: () => Navigator.pop(sheet, entry.key),
                ),
            ]),
          ]),
        ),
      ),
    );
    if (category == null || !context.mounted) return;
    int? id;
    edit!((d) => id = addVisionGoal(d, category));
    if (id != null && context.mounted) {
      await showGoalSheet(context, goalId: id!, category: category, edit: edit!);
    }
  }
}

class _GoalCard extends StatelessWidget {
  const _GoalCard({required this.goal, required this.scale, required this.edit});

  final Map<String, dynamic> goal;
  final double scale;
  final PageEdit? edit;

  @override
  Widget build(BuildContext context) {
    final details = visionCategories[goal['category']] ?? visionCategories['growth']!;
    final done = goal['done'] == true;
    final text = goal['text'] as String? ?? '';
    return Semantics(
      button: edit != null,
      label: '${context.t(details.label)} ${context.t('goal')}: $text',
      child: InkWell(
        key: ValueKey('vision-goal-${goal['id']}'),
        borderRadius: BorderRadius.circular(8 * scale),
        onTap: edit == null
            ? null
            : () => showGoalSheet(context, goalId: goal['id'] as num, category: goal['category'] as String, edit: edit!, initial: goal),
        child: Container(
          constraints: BoxConstraints(maxWidth: 130 * scale * 1.3),
          padding: EdgeInsets.symmetric(horizontal: 7 * scale, vertical: 5 * scale),
          decoration: BoxDecoration(
            color: details.color.withValues(alpha: done ? .6 : 1),
            borderRadius: BorderRadius.circular(8 * scale),
            boxShadow: const [BoxShadow(color: Color(0x26000000), blurRadius: 3, offset: Offset(0, 1))],
          ),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${details.icon} ${context.t(details.label)}${done ? ' ✓' : ''}',
                style: TextStyle(fontSize: 9 * scale * 1.2, color: const Color(0xFF3F2C20), fontWeight: FontWeight.w700)),
            Text(
              text.isEmpty ? '…' : text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11 * scale * 1.2,
                height: 1.15,
                color: const Color(0xFF3F2C20),
                decoration: done ? TextDecoration.lineThrough : null,
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Edit one goal card: text, achieved, delete. [initial] is the card as it is
/// now; for a new goal the sheet starts empty.
Future<void> showGoalSheet(
  BuildContext context, {
  required num goalId,
  required String category,
  required PageEdit edit,
  Map<String, dynamic>? initial,
}) async {
  final controller = TextEditingController(text: initial?['text'] as String? ?? '');
  var done = initial?['done'] == true;
  final details = visionCategories[category] ?? visionCategories['growth']!;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheet) => StatefulBuilder(
      builder: (sheet, setState) => Padding(
        padding: EdgeInsets.fromLTRB(Space.s3, Space.s2, Space.s3, MediaQuery.viewInsetsOf(sheet).bottom + Space.s3),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text('${details.icon} ${sheet.t(details.label)}', style: Theme.of(sheet).textTheme.titleLarge)),
            TextButton(onPressed: () => Navigator.pop(sheet), child: Text(sheet.t('Done'))),
          ]),
          TextField(
            key: const ValueKey('vision-goal-text'),
            controller: controller,
            autofocus: true,
            maxLength: maxVisionGoalLength,
            minLines: 2,
            maxLines: 3,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(hintText: sheet.t('I want to…')),
            onChanged: (v) => edit((d) => updateVisionGoal(d, goalId, text: v)),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(sheet.t('Achieved')),
            value: done,
            onChanged: (v) {
              setState(() => done = v);
              edit((d) => updateVisionGoal(d, goalId, done: v));
            },
          ),
          TextButton.icon(
            icon: Icon(Icons.delete_outline, color: Theme.of(sheet).colorScheme.error),
            label: Text(sheet.t('Delete'), style: TextStyle(color: Theme.of(sheet).colorScheme.error)),
            onPressed: () {
              edit((d) => removeVisionGoal(d, goalId));
              Navigator.pop(sheet);
            },
          ),
        ]),
      ),
    ),
  );
  controller.dispose();
}
