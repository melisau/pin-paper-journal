/// A page that is one picture: how it is drawn, and the sheet that shapes it.
library;

import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../core/l10n.dart';
import '../../core/theme/ink_fonts.dart';
import '../../core/theme/tokens.dart';
import '../../data/journal_page.dart';
import '../../data/page_picture.dart';
import 'page_date_picker.dart';

/// The picture fills its box, enlarged and moved as chosen.
class PagePictureView extends StatefulWidget {
  const PagePictureView({super.key, required this.picture, required this.load, this.onSize});

  final PagePicture picture;
  final Future<Uint8List?> Function() load;

  /// Told once how large the picture itself is, so it can be moved.
  final ValueChanged<ui.Size>? onSize;

  @override
  State<PagePictureView> createState() => _PagePictureViewState();
}

class _PagePictureViewState extends State<PagePictureView> {
  late Future<Uint8List?> _bytes = _load();

  /// An upload swaps `pendingUpload` for `assetId`; the bytes are the same.
  static Object? _source(PagePicture p) => p.photo['id'];

  Future<Uint8List?> _load() async {
    final bytes = await widget.load();
    if (bytes == null || widget.onSize == null) return bytes;
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final descriptor = await ui.ImageDescriptor.encoded(buffer);
    final size = ui.Size(descriptor.width.toDouble(), descriptor.height.toDouble());
    descriptor.dispose();
    buffer.dispose();
    if (mounted) widget.onSize!(size);
    return bytes;
  }

  @override
  void didUpdateWidget(PagePictureView old) {
    super.didUpdateWidget(old);
    if (_source(old.picture) != _source(widget.picture)) _bytes = _load();
  }

  @override
  Widget build(BuildContext context) {
    final focus = FractionalOffset(widget.picture.focusX / 100, widget.picture.focusY / 100);
    return FutureBuilder<Uint8List?>(
      future: _bytes,
      builder: (context, snap) {
        final bytes = snap.data;
        if (bytes == null) {
          final failed = snap.hasError || snap.connectionState == ConnectionState.done;
          return ColoredBox(
            color: const Color(0xFFEFE7D8),
            child: failed
                ? Center(
                    child: Tooltip(
                      message: context.t('Photo could not be opened'),
                      child: const Icon(Icons.broken_image_outlined, size: Sizes.iconLg),
                    ),
                  )
                : null,
          );
        }
        return ClipRect(
          child: Transform.scale(
            scale: widget.picture.zoom,
            alignment: focus,
            child: SizedBox.expand(
              child: Image.memory(bytes, fit: BoxFit.cover, alignment: focus, gaplessPlayback: true, semanticLabel: context.t('Page picture')),
            ),
          ),
        );
      },
    );
  }
}

/// The page's date and title on the picture, straight on it or on a paper label.
class PictureCaption extends StatelessWidget {
  const PictureCaption({super.key, required this.page, required this.picture, required this.width, required this.height, this.onTap});

  final JournalPage page;
  final PagePicture picture;
  final double width, height;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final label = picture.caption == 'label', ink = parseHexColor(picture.ink, PaperColors.defaultInk);
    final words = Column(mainAxisSize: MainAxisSize.min, children: [
      Text(
        formatPageDate(context, page.pageDate),
        textAlign: TextAlign.center,
        style: TextStyle(fontFamily: AppFonts.body, fontSize: width * .03, height: 1.3, letterSpacing: .4, color: ink),
      ),
      SizedBox(height: width * .02),
      Text(
        context.t(page.title),
        textAlign: TextAlign.center,
        maxLines: 4,
        overflow: TextOverflow.ellipsis,
        style: inkStyle('serif', width * (label ? .09 : .12), ink, weight: FontWeight.w500, height: 1.1),
      ),
    ]);
    return Positioned(
      left: width * (label ? .17 : .09),
      right: width * (label ? .17 : .09),
      top: height * (label ? .24 : .09),
      child: GestureDetector(
        key: const ValueKey('picture-caption'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: label
            ? DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0xFFFBF6EA),
                  boxShadow: [BoxShadow(color: const Color(0x66000000), blurRadius: width * .05, offset: Offset(0, width * .015))],
                ),
                child: Container(
                  margin: EdgeInsets.all(width * .016),
                  padding: EdgeInsets.symmetric(vertical: width * .075, horizontal: width * .035),
                  decoration: BoxDecoration(border: Border.all(color: const Color(0x5533261F))),
                  child: words,
                ),
              )
            : words,
      ),
    );
  }
}

enum PictureChoice { own, loosen, remove }

/// Chooses and shapes the page picture. Ready pictures and changes apply at once;
/// the sheet returns the choice that needs the screen behind it.
Future<PictureChoice?> showPagePictureSheet(
  BuildContext context, {
  required JournalPage Function() read,
  required void Function(void Function(Map<String, dynamic> data)) edit,
  required Future<Uint8List?> Function(Map<String, dynamic> photo) load,
  required Future<void> Function(String id, String ink) onReady,
}) =>
    showModalBottomSheet<PictureChoice>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _PictureSheet(read: read, edit: edit, load: load, onReady: onReady),
    );

class _PictureSheet extends StatefulWidget {
  const _PictureSheet({required this.read, required this.edit, required this.load, required this.onReady});

  final JournalPage Function() read;
  final void Function(void Function(Map<String, dynamic> data)) edit;
  final Future<Uint8List?> Function(Map<String, dynamic> photo) load;
  final Future<void> Function(String id, String ink) onReady;

  @override
  State<_PictureSheet> createState() => _PictureSheetState();
}

class _PictureSheetState extends State<_PictureSheet> {
  late final _title = TextEditingController(text: widget.read().data['title'] as String? ?? '');
  bool _busy = false;
  ui.Size? _image;
  double _zoomAtStart = 1;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  void _change(Map<String, dynamic> changes) {
    widget.edit((data) => editPagePicture(data, changes));
    setState(() {});
  }

  Future<void> _ready(String id, String ink) async {
    setState(() => _busy = true);
    try {
      await widget.onReady(id, ink);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// The page in small: drag moves the picture, two fingers enlarge it.
  Widget _preview(PagePicture picture) {
    const size = ui.Size(147, 210);
    return Center(
      child: GestureDetector(
        key: const ValueKey('picture-preview'),
        onScaleStart: (_) => _zoomAtStart = picture.zoom,
        onScaleUpdate: (d) {
          final now = pagePicture(widget.read());
          if (now == null) return;
          final image = _image;
          final focus = image == null ? null : movedFocus(now, page: size, image: image, delta: d.focalPointDelta);
          _change({
            if (focus != null) ...{'focusX': _round(focus.x), 'focusY': _round(focus.y)},
            if (d.pointerCount > 1) 'zoom': _round((_zoomAtStart * d.scale).clamp(1, maxPictureZoom).toDouble()),
          });
        },
        child: ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: SizedBox.fromSize(
            size: size,
            child: PagePictureView(
              key: ValueKey(picture.photo['id']),
              picture: picture,
              load: () => widget.load(picture.photo),
              onSize: (value) => _image = value,
            ),
          ),
        ),
      ),
    );
  }

  static double _round(double value) => double.parse(value.toStringAsFixed(2));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), picture = pagePicture(widget.read());
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(Space.s2, 0, Space.s2, Space.s2 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(context.t('Full-page picture'), style: theme.textTheme.titleLarge),
          const SizedBox(height: Space.half),
          Text(
            context.t(picture == null
                ? 'One picture from edge to edge, like a cover.'
                : 'Drag the small page to move the picture. Your writing is kept and returns when you remove it.'),
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: Space.s2),
          if (picture != null) ...[
            _preview(picture),
            Row(children: [
              Text(context.t('Zoom'), style: theme.textTheme.labelLarge),
              Expanded(
                child: Slider(
                  key: const ValueKey('picture-zoom'),
                  value: picture.zoom,
                  min: 1,
                  max: maxPictureZoom,
                  onChanged: (v) => _change({'zoom': _round(v)}),
                ),
              ),
            ]),
            Wrap(spacing: Space.s1, children: [
              for (final entry in pictureCaptions.entries)
                ChoiceChip(
                  key: ValueKey('caption-${entry.key}'),
                  label: Text(context.t(entry.value)),
                  selected: picture.caption == entry.key,
                  onSelected: (_) => _change({'caption': entry.key}),
                ),
            ]),
            if (picture.caption != 'none') ...[
              const SizedBox(height: Space.s1),
              TextField(
                key: const ValueKey('picture-title'),
                controller: _title,
                maxLength: 80,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(labelText: context.t('Page title')),
                onChanged: (v) => widget.edit((data) => data['title'] = v),
              ),
            ],
            const SizedBox(height: Space.s2),
          ],
          Row(children: [
            for (final ready in readyPictures)
              Expanded(
                child: InkWell(
                  key: ValueKey('ready-${ready.id}'),
                  onTap: _busy ? null : () => unawaited(_ready(ready.id, ready.ink)),
                  borderRadius: BorderRadius.circular(Radii.control),
                  child: Padding(
                    padding: const EdgeInsets.all(Space.half),
                    child: Column(children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: Image.asset('assets/pictures/${ready.id}-small.webp', width: 56, height: 80, fit: BoxFit.cover),
                      ),
                      const SizedBox(height: Space.half),
                      Text(context.t(ready.name), style: theme.textTheme.labelMedium, textAlign: TextAlign.center),
                    ]),
                  ),
                ),
              ),
          ]),
          const SizedBox(height: Space.s1),
          ListTile(
            key: const ValueKey('own-picture'),
            leading: const Icon(Icons.add_photo_alternate_outlined),
            title: Text(context.t('Fill the page with my picture')),
            onTap: _busy ? null : () => Navigator.pop(context, PictureChoice.own),
          ),
          if (picture != null) ...[
            ListTile(
              key: const ValueKey('loosen-picture'),
              leading: const Icon(Icons.photo_outlined),
              title: Text(context.t('Turn back into a photo')),
              onTap: () => Navigator.pop(context, PictureChoice.loosen),
            ),
            ListTile(
              key: const ValueKey('remove-picture'),
              leading: Icon(Icons.delete_outline, color: theme.colorScheme.error),
              title: Text(context.t('Remove picture')),
              onTap: () => Navigator.pop(context, PictureChoice.remove),
            ),
          ],
        ]),
      ),
    );
  }
}
