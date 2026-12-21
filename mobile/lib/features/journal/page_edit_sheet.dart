import 'package:material_ui/material_ui.dart';

import '../../core/l10n.dart';
import '../../core/theme/ink_fonts.dart';
import '../../core/theme/tokens.dart';
import '../../data/journal_page.dart';
import '../../data/page_templates.dart';
import '../../state/journal_controller.dart';
import 'page_date_picker.dart';

/// Title, lists and paper style of one page (the note is written on the page itself). Every change is applied at once
/// and autosaved by the journal controller.
///
/// The sheet opens low, so the page stays in view above it and every change shows on the page as it is made. It can be
/// dragged up for the longer settings and back down to look at the page. [extent] follows the sheet's height (as a
/// share of the screen) so the screen behind can fit the page into the space above it; it is 0 again once the sheet
/// closes.
Future<void> showPageEditSheet(BuildContext context, JournalController journal, int index, {ValueNotifier<double>? extent}) async {
  extent?.value = pageEditSheetSize;
  try {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      // A light scrim: the page behind is the preview, so it must stay easy to see.
      barrierColor: Colors.black12,
      builder: (context) => NotificationListener<DraggableScrollableNotification>(
        onNotification: (n) {
          extent?.value = n.extent;
          return false;
        },
        child: DraggableScrollableSheet(
          key: const ValueKey('page-edit-sheet'),
          expand: false,
          initialChildSize: pageEditSheetSize,
          minChildSize: .2,
          maxChildSize: .92,
          snap: true,
          snapSizes: const [pageEditSheetSize],
          builder: (context, scroll) => _PageEditor(journal: journal, index: index, scroll: scroll),
        ),
      ),
    );
  } finally {
    extent?.value = 0;
  }
}

/// How much of the screen the page editor takes when it opens.
const pageEditSheetSize = .42;

class _PageEditor extends StatefulWidget {
  const _PageEditor({required this.journal, required this.index, required this.scroll});

  final JournalController journal;
  final int index;
  final ScrollController scroll;

  @override
  State<_PageEditor> createState() => _PageEditorState();
}

const templateLabels = {
  'free': 'Free writing',
  'habit': 'Habit tracker',
  'mood': 'Mood tracker',
  'weekly': 'Weekly planner',
  'todo': 'To-do checklist',
  'vision': 'Vision board',
};

class _PageEditorState extends State<_PageEditor> {
  JournalPage get page => widget.journal.pages[widget.index];
  late final _title = TextEditingController(text: page.data['title'] as String? ?? '');
  final _newJoy = TextEditingController();
  final _newTask = TextEditingController();

  @override
  void dispose() {
    for (final c in [_title, _newJoy, _newTask]) {
      c.dispose();
    }
    super.dispose();
  }

  void _edit(void Function(Map<String, dynamic> data) change) {
    widget.journal.updatePage(widget.index, change);
    setState(() {});
  }

  void _addItem(String list, TextEditingController input) {
    final text = input.text.trim();
    if (text.isEmpty) return;
    _edit((data) {
      final items = (data[list] as List?) ?? <dynamic>[];
      items.add({'id': JournalPage.nextId(JournalPage(id: '', data: data).joys + JournalPage(id: '', data: data).todoItems), 'text': text, 'done': false});
      data[list] = items;
    });
    input.clear();
  }

  Future<void> _pickDate() async {
    final picked = await showPageDatePicker(context, initial: page.pageDate);
    if (picked == null || !mounted) return;
    _edit((d) => d['pageDate'] = picked);
  }

  void _removeItem(String list, Object id) =>
      _edit((data) => data[list] = ((data[list] as List?) ?? []).where((i) => (i as Map)['id'] != id).toList());

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = page;
    final locked = p.data['templateLocked'] == true;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ListView(
        controller: widget.scroll,
        padding: const EdgeInsets.fromLTRB(Space.s3, 0, Space.s3, Space.s4),
        children: [
          // Grab bar: dragging anywhere on the sheet resizes it; this shows that it can be dragged.
          Center(
            child: Container(
              key: const ValueKey('page-edit-handle'),
              margin: const EdgeInsets.symmetric(vertical: Space.s1),
              width: 36,
              height: 4,
              decoration: BoxDecoration(color: theme.colorScheme.outlineVariant, borderRadius: BorderRadius.circular(2)),
            ),
          ),
          Row(children: [
            Expanded(child: Text(context.t('Edit page'), style: theme.textTheme.titleLarge)),
            TextButton(onPressed: () => Navigator.pop(context), child: Text(context.t('Done'))),
          ]),
          // The look of the page comes first: it is what the page above
          // previews while the editor sits low on the screen.
          Text(context.t('Writing style'), style: theme.textTheme.titleMedium),
          const SizedBox(height: Space.s1),
          Wrap(spacing: Space.s1, runSpacing: Space.s1, children: [
            for (final f in pageFonts)
              ChoiceChip(
                key: ValueKey('font-$f'),
                label: Text(context.t(pageFontLabels[f]!), style: inkStyle(f, 16, theme.colorScheme.onSurface, height: 1.2)),
                selected: p.font == f || (!pageFonts.contains(p.font) && f == 'hand'),
                onSelected: (_) => _edit((d) => d['font'] = f),
              ),
          ]),
          Row(children: [
            SizedBox(width: 64, child: Text(context.t('Size'))),
            Expanded(
              child: Slider(
                key: const ValueKey('font-size'),
                value: p.fontSize.clamp(12, 34).toDouble(),
                min: 12,
                max: 34,
                divisions: 22,
                semanticFormatterCallback: (v) => '${v.round()}',
                onChanged: (v) => _edit((d) => d['fontSize'] = v.round()),
              ),
            ),
            SizedBox(width: 40, child: Text('${p.fontSize.round()}')),
          ]),
          const SizedBox(height: Space.s3),
          Text(context.t('Paper'), style: theme.textTheme.titleMedium),
          const SizedBox(height: Space.s1),
          Wrap(spacing: Space.s1, runSpacing: Space.s1, children: [
            for (final entry in PaperColors.papers.entries)
              _Swatch(
                color: entry.value,
                label: entry.key,
                selected: parseHexColor(p.paperColor, PaperColors.defaultPaper) == entry.value,
                onTap: () => _edit((d) {
                  d['paperColor'] = colorToHex(entry.value);
                  if (entry.key == 'Midnight black') d['textColor'] = '#f5efe4';
                }),
              ),
          ]),
          const SizedBox(height: Space.s2),
          Text(context.t('Ink'), style: theme.textTheme.titleMedium),
          const SizedBox(height: Space.s1),
          Wrap(spacing: Space.s1, runSpacing: Space.s1, children: [
            for (final ink in PaperColors.inks)
              _Swatch(
                color: ink,
                label: colorToHex(ink),
                selected: parseHexColor(p.textColor, PaperColors.defaultInk) == ink,
                onTap: () => _edit((d) => d['textColor'] = colorToHex(ink)),
              ),
          ]),
          const SizedBox(height: Space.s3),
          TextField(
            controller: _title,
            decoration: InputDecoration(labelText: context.t('Title')),
            textCapitalization: TextCapitalization.sentences,
            onChanged: (v) => _edit((d) => d['title'] = v),
          ),
          const SizedBox(height: Space.s1),
          // The page's day: change it to write an entry for an earlier day.
          ListTile(
            key: const ValueKey('page-date'),
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event_outlined),
            title: Text(context.t('Date')),
            subtitle: Text(formatPageDate(context, p.pageDate)),
            trailing: TextButton(
              key: const ValueKey('page-date-change'),
              onPressed: _pickDate,
              child: Text(context.t('Change date')),
            ),
            onTap: _pickDate,
          ),
          const SizedBox(height: Space.s3),
          if (p.template != 'free') ...[
            Row(children: [
              Expanded(child: Text(context.t(templateLabels[p.template] ?? 'Free writing'), style: theme.textTheme.titleMedium)),
              TextButton.icon(
                key: const ValueKey('remove-area'),
                onPressed: locked ? null : () => _edit((d) => applyTemplate(d, 'free')),
                icon: const Icon(Icons.delete_outline, size: Sizes.iconMd),
                label: Text(context.t('Remove area')),
              ),
            ]),
            if (p.template != 'vision') ...[
            const SizedBox(height: Space.s1),
            TextFormField(
              key: ValueKey('template-title-${p.template}'),
              initialValue: p.templateTitle,
              maxLength: 48,
              decoration: InputDecoration(labelText: context.t('Template title')),
              onChanged: (v) => _edit((d) => d['templateTitle'] = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(context.t('Card background')),
              value: p.data['templateBackground'] != false,
              onChanged: (v) => _edit((d) => d['templateBackground'] = v),
            ),
            SwitchListTile(
              key: const ValueKey('template-lock'),
              contentPadding: EdgeInsets.zero,
              secondary: Icon(locked ? Icons.lock_outline : Icons.lock_open_outlined),
              title: Text(context.t(locked ? 'Unlock template' : 'Lock template')),
              value: locked,
              onChanged: (v) => _edit((d) => d['templateLocked'] = v),
            ),
            _layoutSlider(context, 'Width', 'width', 30, 95),
            _layoutSlider(context, 'Height', 'height', 15, 80),
            _layoutSlider(context, 'Left', 'x', 0, 70),
            _layoutSlider(context, 'Top', 'y', 0, 80),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: locked ? null : () => _edit((d) => d['templateLayout'] =
                    Map<String, dynamic>.from(p.template == 'vision' ? visionTemplateLayout : defaultTemplateLayout)),
                child: Text(context.t('Reset position')),
              ),
            ),
            ],
          ],
          if (p.template == 'todo') ...[
            const SizedBox(height: Space.s3),
            Text(context.t('To-do list'), style: theme.textTheme.titleMedium),
            ..._itemList('todoItems', p.todoItems),
            _addRow(_newTask, context.t('Add a task'), () => _addItem('todoItems', _newTask)),
          ],
          if (p.joysVisible) ...[
            const SizedBox(height: Space.s3),
            Row(children: [
              Expanded(child: Text(context.t('Little notes'), style: theme.textTheme.titleMedium)),
              TextButton.icon(
                key: const ValueKey('remove-joys'),
                onPressed: () => _edit((d) => d['joysVisible'] = false),
                icon: const Icon(Icons.delete_outline, size: Sizes.iconMd),
                label: Text(context.t('Remove area')),
              ),
            ]),
            ..._itemList('joys', p.joys),
            _addRow(_newJoy, context.t('Add a joy'), () => _addItem('joys', _newJoy)),
          ],
        ],
      ),
    );
  }

  Widget _layoutSlider(BuildContext context, String label, String key, double min, double max) {
    final layout = page.data['templateLayout'];
    final fallback = (p.template == 'vision' ? visionTemplateLayout : defaultTemplateLayout)[key]!;
    final value = ((layout is Map ? layout[key] : null) as num? ?? fallback).toDouble().clamp(min, max);
    return Row(children: [
      SizedBox(width: 64, child: Text(context.t(label))),
      Expanded(
        child: Slider(
          value: value,
          min: min,
          max: max,
          semanticFormatterCallback: (v) => '${v.round()}%',
          onChanged: page.data['templateLocked'] == true ? null : (v) => _edit((d) {
            final current = d['templateLayout'] is Map ? Map<String, dynamic>.from(d['templateLayout'] as Map) : Map<String, dynamic>.from(defaultTemplateLayout);
            current[key] = v.round();
            d['templateLayout'] = current;
          }),
        ),
      ),
      SizedBox(width: 40, child: Text('${value.round()}%')),
    ]);
  }

  JournalPage get p => page;

  List<Widget> _itemList(String list, List<Map<String, dynamic>> items) => [
        for (final item in items)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: item['done'] == true,
            title: Text(context.t(item['text'] as String? ?? '')),
            onChanged: (v) => _edit((d) {
              for (final i in (d[list] as List).cast<Map>()) {
                if (i['id'] == item['id']) i['done'] = v == true;
              }
            }),
            secondary: IconButton(
              tooltip: context.t('Delete'),
              icon: const Icon(Icons.close, size: Sizes.iconMd),
              onPressed: () => _removeItem(list, item['id'] as Object),
            ),
          ),
      ];

  Widget _addRow(TextEditingController controller, String hint, VoidCallback onAdd) => Row(children: [
        Expanded(
          child: TextField(
            controller: controller,
            decoration: InputDecoration(hintText: hint),
            onSubmitted: (_) => onAdd(),
          ),
        ),
        const SizedBox(width: Space.s1),
        IconButton.filled(tooltip: hint, icon: const Icon(Icons.add), onPressed: onAdd),
      ]);
}

class _Swatch extends StatelessWidget {
  const _Swatch({required this.color, required this.label, required this.selected, required this.onTap});

  final Color color;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox.square(
          dimension: Sizes.touchTarget,
          child: Center(
            child: AnimatedContainer(
              duration: Motion.fast,
              width: Sizes.controlSm,
              height: Sizes.controlSm,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: Border.all(color: selected ? scheme.primary : scheme.outline, width: selected ? 3 : 1),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
