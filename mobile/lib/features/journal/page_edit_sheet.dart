import 'package:material_ui/material_ui.dart';

import '../../core/l10n.dart';
import '../../core/theme/tokens.dart';
import '../../data/journal_page.dart';
import '../../state/journal_controller.dart';

/// Text, lists and paper style of one page. Every change is applied at once
/// and autosaved by the journal controller.
Future<void> showPageEditSheet(BuildContext context, JournalController journal, int index) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: .85,
        maxChildSize: .95,
        builder: (context, scroll) => _PageEditor(journal: journal, index: index, scroll: scroll),
      ),
    );

class _PageEditor extends StatefulWidget {
  const _PageEditor({required this.journal, required this.index, required this.scroll});

  final JournalController journal;
  final int index;
  final ScrollController scroll;

  @override
  State<_PageEditor> createState() => _PageEditorState();
}

class _PageEditorState extends State<_PageEditor> {
  JournalPage get page => widget.journal.pages[widget.index];
  late final _title = TextEditingController(text: page.data['title'] as String? ?? '');
  late final _note = TextEditingController(text: page.note);
  final _newJoy = TextEditingController();
  final _newTask = TextEditingController();

  @override
  void dispose() {
    for (final c in [_title, _note, _newJoy, _newTask]) {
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

  void _removeItem(String list, Object id) =>
      _edit((data) => data[list] = ((data[list] as List?) ?? []).where((i) => (i as Map)['id'] != id).toList());

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = page;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ListView(
        controller: widget.scroll,
        padding: const EdgeInsets.fromLTRB(Space.s3, 0, Space.s3, Space.s4),
        children: [
          Row(children: [
            Expanded(child: Text(context.t('Edit page'), style: theme.textTheme.titleLarge)),
            TextButton(onPressed: () => Navigator.pop(context), child: Text(context.t('Done'))),
          ]),
          const SizedBox(height: Space.s2),
          TextField(
            controller: _title,
            decoration: InputDecoration(labelText: context.t('Title')),
            textCapitalization: TextCapitalization.sentences,
            onChanged: (v) => _edit((d) => d['title'] = v),
          ),
          const SizedBox(height: Space.s2),
          TextField(
            key: const ValueKey('page-writing'),
            controller: _note,
            minLines: 5,
            maxLines: 12,
            decoration: InputDecoration(labelText: context.t('Note'), alignLabelWithHint: true),
            textCapitalization: TextCapitalization.sentences,
            onChanged: (v) => _edit((d) => d['note'] = v),
          ),
          if (p.template == 'todo') ...[
            const SizedBox(height: Space.s3),
            Text(context.t('To-do list'), style: theme.textTheme.titleMedium),
            ..._itemList('todoItems', p.todoItems),
            _addRow(_newTask, context.t('Add a task'), () => _addItem('todoItems', _newTask)),
          ],
          const SizedBox(height: Space.s3),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(context.t('Show little joys')),
            value: p.joysVisible,
            onChanged: (v) => _edit((d) => d['joysVisible'] = v),
          ),
          if (p.joysVisible) ...[
            ..._itemList('joys', p.joys),
            _addRow(_newJoy, context.t('Add a joy'), () => _addItem('joys', _newJoy)),
          ],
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
        ],
      ),
    );
  }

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
