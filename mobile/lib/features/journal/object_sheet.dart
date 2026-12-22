import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n.dart';
import '../../core/theme/tokens.dart';
import '../../data/journal_page.dart';
import 'photo_frame.dart';

typedef ObjectEdit = void Function(void Function(Map<dynamic, dynamic> target) change);

const _frameLabels = {
  'none': 'No frame',
  'polaroid': 'Instant photo',
  'thin': 'Thin white',
  'tape': 'Taped',
  'film': 'Film',
};

const _shapeLabels = {
  'square': 'Original',
  'soft': 'Soft corners',
  'round': 'Round',
  'wavy': 'Wavy',
};

/// Options for the tapped photo, sticker or text. Changes apply to the page
/// at once; the sheet returns 'edit', 'fill' or 'remove' when the person picks those.
Future<String?> showObjectSheet(
  BuildContext context, {
  required String list,
  required Map<dynamic, dynamic>? Function() read,
  required ObjectEdit edit,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (context) => _ObjectSheet(list: list, read: read, edit: edit),
  );
}

class _ObjectSheet extends StatefulWidget {
  const _ObjectSheet({required this.list, required this.read, required this.edit});

  final String list;
  final Map<dynamic, dynamic>? Function() read;
  final ObjectEdit edit;

  @override
  State<_ObjectSheet> createState() => _ObjectSheetState();
}

class _ObjectSheetState extends State<_ObjectSheet> {
  bool get _photo => widget.list == 'photos';
  bool get _text => widget.list == 'freeTexts';

  void _change(void Function(Map<dynamic, dynamic> target) change) {
    widget.edit(change);
    setState(() {});
  }

  void _resize(double factor) {
    final lo = _photo ? 80 : _text ? 12 : 20;
    final hi = _photo ? 420 : _text ? 48 : 160;
    _change((t) => t['size'] = (numOr(t['size'], _photo ? 180 : _text ? 18 : 52) * factor).clamp(lo, hi).round());
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.read();
    final theme = Theme.of(context);
    if (item == null) return const SizedBox.shrink();
    final frame = photoFrameStyle(item.cast<String, dynamic>()) ?? 'none';
    final shape = item['shape'] as String? ?? 'square';
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(Space.s2, 0, Space.s2, Space.s2 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            IconButton.filledTonal(tooltip: '−', icon: const Icon(Icons.remove), onPressed: () => _resize(1 / 1.15)),
            const SizedBox(width: Space.s2),
            Text(context.t('Size'), style: theme.textTheme.labelLarge),
            const SizedBox(width: Space.s2),
            IconButton.filledTonal(tooltip: '+', icon: const Icon(Icons.add), onPressed: () => _resize(1.15)),
          ]),
          const SizedBox(height: Space.s1),
          _RotationRow(
            key: ValueKey('rotation-${widget.list}'),
            degrees: normalizeDegrees(numOr(item['rotation'], 0)),
            onChanged: (v) => _change((t) => t['rotation'] = normalizeDegrees(v)),
          ),
          if (_photo) ...[
            const SizedBox(height: Space.s1),
            Text(context.t('Frame'), style: theme.textTheme.titleSmall),
            const SizedBox(height: Space.s1),
            Wrap(spacing: Space.s1, runSpacing: Space.s1, children: [
              for (final entry in _frameLabels.entries)
                ChoiceChip(
                  key: ValueKey('frame-${entry.key}'),
                  label: Text(context.t(entry.value)),
                  selected: frame == entry.key,
                  onSelected: (_) => _change((t) {
                    t['framed'] = entry.key != 'none';
                    if (entry.key == 'none') {
                      t.remove('frameStyle');
                    } else {
                      t['frameStyle'] = entry.key;
                    }
                  }),
                ),
            ]),
            const SizedBox(height: Space.s1),
            Text(context.t('Shape'), style: theme.textTheme.titleSmall),
            const SizedBox(height: Space.s1),
            Wrap(spacing: Space.s1, runSpacing: Space.s1, children: [
              for (final entry in _shapeLabels.entries)
                ChoiceChip(
                  key: ValueKey('shape-${entry.key}'),
                  label: Text(context.t(entry.value)),
                  selected: shape == entry.key,
                  onSelected: (_) => _change((t) => t['shape'] = entry.key),
                ),
            ]),
          ],
          const SizedBox(height: Space.s1),
          if (_text)
            ListTile(
              key: const ValueKey('edit-free-text'),
              leading: const Icon(Icons.edit_outlined),
              title: Text(context.t('Edit text')),
              onTap: () => Navigator.pop(context, 'edit'),
            ),
          if (_photo)
            ListTile(
              key: const ValueKey('fill-page'),
              leading: const Icon(Icons.crop_portrait_outlined),
              title: Text(context.t('Fill the page with this photo')),
              onTap: () => Navigator.pop(context, 'fill'),
            ),
          ListTile(
            leading: Icon(Icons.delete_outline, color: theme.colorScheme.error),
            title: Text(context.t(_photo ? 'Remove photo' : _text ? 'Remove text' : 'Remove sticker')),
            onTap: () => Navigator.pop(context, 'remove'),
          ),
        ]),
      ),
    );
  }
}

/// Turn by finger on the page, or here: a slider and an exact degree value.
class _RotationRow extends StatefulWidget {
  const _RotationRow({super.key, required this.degrees, required this.onChanged});

  final double degrees;
  final ValueChanged<double> onChanged;

  @override
  State<_RotationRow> createState() => _RotationRowState();
}

class _RotationRowState extends State<_RotationRow> {
  late final _field = TextEditingController(text: _format(widget.degrees));
  final _focus = FocusNode();

  static String _format(double d) => d == d.roundToDouble() ? d.round().toString() : d.toString();

  @override
  void didUpdateWidget(_RotationRow old) {
    super.didUpdateWidget(old);
    // Follow the slider and the reset button, but never rewrite what is being typed.
    if (!_focus.hasFocus && double.tryParse(_field.text.replaceAll(',', '.')) != widget.degrees) {
      _field.text = _format(widget.degrees);
    }
  }

  @override
  void dispose() {
    _field.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      const Icon(Icons.rotate_right, size: Sizes.iconMd),
      Expanded(
        child: Slider(
          key: const ValueKey('rotation-slider'),
          value: widget.degrees.clamp(-180, 180).toDouble(),
          min: -180,
          max: 180,
          divisions: 72,
          semanticFormatterCallback: (v) => '${v.round()}°',
          onChanged: widget.onChanged,
        ),
      ),
      SizedBox(
        width: 84,
        child: TextField(
          key: const ValueKey('rotation-degrees'),
          controller: _field,
          focusNode: _focus,
          keyboardType: const TextInputType.numberWithOptions(signed: true, decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[-0-9.,]'))],
          textAlign: TextAlign.end,
          decoration: InputDecoration(isDense: true, suffixText: '°', labelText: context.t('Degrees')),
          onChanged: (v) {
            final parsed = double.tryParse(v.replaceAll(',', '.'));
            if (parsed != null) widget.onChanged(parsed);
          },
        ),
      ),
      IconButton(
        key: const ValueKey('rotation-reset'),
        tooltip: context.t('Straighten'),
        icon: const Icon(Icons.restart_alt),
        onPressed: widget.degrees == 0 ? null : () => widget.onChanged(0),
      ),
    ]);
  }
}
