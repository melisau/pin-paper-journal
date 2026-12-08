import 'package:material_ui/material_ui.dart';

import '../../core/l10n.dart';
import '../../core/theme/tokens.dart';
import '../../data/journal_page.dart';
import '../../widgets/cover_image.dart';

/// Create or rename a journal. Returns the edited metadata (id empty when new).
Future<Book?> showJournalForm(BuildContext context, {Book? existing, String? initialCover}) {
  return showModalBottomSheet<Book>(
    context: context,
    isScrollControlled: true,
    builder: (context) => _JournalForm(existing: existing, initialCover: initialCover),
  );
}

class _JournalForm extends StatefulWidget {
  const _JournalForm({this.existing, this.initialCover});

  final Book? existing;
  final String? initialCover;

  @override
  State<_JournalForm> createState() => _JournalFormState();
}

class _JournalFormState extends State<_JournalForm> {
  late final _title = TextEditingController(text: widget.existing?.title ?? '');
  late final _label = TextEditingController(text: widget.existing?.label ?? '');
  late String? _cover = widget.existing?.cover ?? widget.initialCover;
  // Start the cover strip scrolled to the selected cover (ice blue for new journals).
  late final _coverScroll = ScrollController(
    initialScrollOffset: (Book.covers.indexOf(_cover ?? '').clamp(0, Book.covers.length) * 104.0 - 100).clamp(0, double.infinity),
  );

  @override
  void dispose() {
    _title.dispose();
    _label.dispose();
    _coverScroll.dispose();
    super.dispose();
  }

  void _save() {
    final existing = widget.existing;
    // New journals may be created without a name, like on the web.
    final title = _title.text.trim().isEmpty && existing == null ? 'Untitled Journal' : _title.text.trim();
    if (title.isEmpty) return;
    Navigator.pop(
      context,
      existing != null
          ? existing.copyWith(title: title, label: _label.text.trim(), cover: _cover)
          : Book(id: '', title: title, tone: 'rose', label: 'new memories', cover: _cover),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(Space.s3, 0, Space.s3, Space.s3),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(context.t(widget.existing == null ? 'Set up your journal' : 'Rename'), style: theme.textTheme.titleLarge),
            const SizedBox(height: Space.s3),
            TextField(
              controller: _title,
              autofocus: widget.existing != null,
              maxLength: 80,
              decoration: InputDecoration(labelText: context.t('Title'), hintText: context.t('Untitled Journal')),
              textInputAction: TextInputAction.next,
              onChanged: (_) => setState(() {}),
            ),
            if (widget.existing != null) ...[
              const SizedBox(height: Space.s1),
              TextField(
                controller: _label,
                maxLength: 60,
                decoration: InputDecoration(labelText: context.t('Label')),
                onSubmitted: (_) => _save(),
              ),
            ],
            const SizedBox(height: Space.s1),
            Text(context.t('Cover'), style: theme.textTheme.labelLarge),
            const SizedBox(height: Space.s1),
            SizedBox(
              height: 120,
              child: ListView.separated(
                controller: _coverScroll,
                scrollDirection: Axis.horizontal,
                itemCount: Book.covers.length,
                separatorBuilder: (_, _) => const SizedBox(width: Space.s1),
                itemBuilder: (context, i) {
                  final id = Book.covers[i];
                  final selected = id == _cover;
                  return Semantics(
                    selected: selected,
                    button: true,
                    label: '${context.t('Cover')} ${i + 1}',
                    child: GestureDetector(
                      onTap: () => setState(() => _cover = id),
                      child: AnimatedContainer(
                        duration: Motion.fast,
                        padding: const EdgeInsets.all(Space.half),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(Radii.control),
                          border: Border.all(color: selected ? theme.colorScheme.primary : Colors.transparent, width: 2),
                        ),
                        child: CoverImage(cover: id, tone: 'rose'),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: Space.s3),
            FilledButton(
              onPressed: widget.existing != null && _title.text.trim().isEmpty ? null : _save,
              child: Text(context.t(widget.existing == null ? 'Create journal' : 'Save')),
            ),
          ]),
        ),
      ),
    );
  }
}
