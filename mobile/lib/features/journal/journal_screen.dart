import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:share_plus/share_plus.dart';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n.dart';
import '../../core/theme/ink_fonts.dart';
import '../../core/theme/tokens.dart';
import '../../data/journal_page.dart';
import '../../data/page_templates.dart';
import '../../state/journal_controller.dart';
import '../../state/session_controller.dart';
import '../../widgets/brand_header.dart';
import '../drawing/drawing_overlay.dart';
import '../drawing/drawing_session.dart';
import 'add_area_sheet.dart';
import 'object_sheet.dart';
import 'page_date_picker.dart';
import 'page_edit_sheet.dart';
import 'page_order_sheet.dart';
import 'page_turn.dart';
import 'paper_page.dart';
import 'sticker_sheet.dart';

/// Hands a finished page image to the system share sheet. Tests replace it.
Future<void> Function(Uint8List png, String name, String text) sharePageImage = (png, name, text) async {
  await SharePlus.instance.share(ShareParams(
    files: [XFile.fromData(png, mimeType: 'image/png', name: name)],
    fileNameOverrides: [name],
    text: text,
  ));
};

/// What the journal does right after it opens (library quick actions).
enum JournalStart { write, photo, sticker, vision }

class JournalScreen extends StatefulWidget {
  const JournalScreen({super.key, required this.book, this.startPageId, this.start, this.board = false});

  final Book book;

  /// Opens on this page instead of the first one, when it still exists.
  final String? startPageId;
  final JournalStart? start;

  /// The standalone vision board: one page, no page management.
  final bool board;

  @override
  State<JournalScreen> createState() => _JournalScreenState();
}

class _JournalScreenState extends State<JournalScreen> implements PageHost {
  late final JournalController _journal;
  final _pager = PageController();
  int _index = 0;
  bool _busy = false;
  bool _drawing = false;
  bool _reading = false;
  bool _writing = false;
  // Height of the page area before the keyboard opened; the page keeps it while writing.
  double? _pageAreaHeight;
  final _noteField = TextEditingController();
  final _captureKey = GlobalKey();
  late final DrawingSession _pen;
  bool _startApplied = false;

  /// Runs once, when the pages are first available.
  void _applyStart() {
    if (_startApplied || _journal.saveState == SaveState.loading || _journal.pages.isEmpty) return;
    _startApplied = true;
    var at = _journal.pages.indexWhere((p) => p.id == widget.startPageId);
    if (widget.board) {
      if (_journal.saveState != SaveState.conflict && _journal.pages.first.template != 'vision') {
        _journal.updatePage(0, (data) {
          applyTemplate(data, 'vision');
          data['pageName'] = 'Vision board';
          data['title'] = 'Vision board';
        });
      }
      setState(() => _index = 0);
      return;
    }
    if (widget.start == JournalStart.vision) {
      at = _journal.pages.indexWhere((p) => p.template == 'vision');
      if (at < 0 && _journal.saveState != SaveState.conflict) {
        at = _journal.addPage();
        _journal.updatePage(at, (data) => applyTemplate(data, 'vision'));
      }
    }
    if (at < 0 && widget.start != null) at = _journal.pages.length - 1;
    if (at < 0) return;
    setState(() => _index = at);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_pager.hasClients) _pager.jumpToPage(at);
      switch (widget.start) {
        case JournalStart.write:
          _startWriting();
        case JournalStart.photo:
          _addPhoto();
        case JournalStart.sticker:
          _addSticker();
        case JournalStart.vision || null:
          break;
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _journal = JournalController(session: SessionScope.read(context), book: widget.book)..open();
    _journal.addListener(_applyStart);
    _pen = DrawingSession(
      read: () => _index < _journal.pages.length ? _journal.pages[_index].drawingData : null,
      write: (drawing) => _journal.updatePage(_index, (data) {
        if (drawing == null) {
          data.remove('drawingData');
        } else {
          data['drawingData'] = drawing;
        }
      }),
      onError: (error) {
        if (mounted) _snack(context.t('This drawing is too large to save. Keep this page open and simplify the drawing.'));
      },
    );
  }

  void _toggleDrawing(bool on) {
    _pen.resetHistory();
    if (on && _index < _journal.pages.length) _pen.fontSize = _journal.pages[_index].fontSize;
    setState(() => _drawing = on);
  }

  @override
  void dispose() {
    _pen.dispose();
    _journal.dispose();
    _pager.dispose();
    _noteField.dispose();
    super.dispose();
  }

  // ----- PageHost -----

  @override
  Future<Uint8List?> photoBytes(Map<String, dynamic> photo) => _journal.photoBytes(photo);

  @override
  void transformObject(String list, Object id, double x, double y, double turnDegrees, double sizeFactor) {
    final isPhoto = list == 'photos', isText = list == 'freeTexts';
    _journal.updatePage(_index, (data) {
      for (final item in (data[list] as List? ?? const []).cast<Map>()) {
        if (item['id'] != id) continue;
        item['x'] = double.parse(x.toStringAsFixed(2));
        item['y'] = double.parse(y.toStringAsFixed(2));
        if (turnDegrees != 0) item['rotation'] = normalizeDegrees(numOr(item['rotation'], 0) + turnDegrees);
        if (sizeFactor != 1) {
          final lo = isPhoto ? 80 : isText ? 12 : 20, hi = isPhoto ? 420 : isText ? 48 : 160;
          item['size'] = (numOr(item['size'], isPhoto ? 180 : isText ? 18 : 52) * sizeFactor).clamp(lo, hi).round();
        }
      }
    });
  }

  @override
  void selectObject(String list, Map<String, dynamic> item) async {
    final id = item['id'];
    Map<dynamic, dynamic>? find(Map<String, dynamic> data) =>
        (data[list] as List? ?? const []).cast<Map>().where((i) => i['id'] == id).firstOrNull;
    final action = await showObjectSheet(
      context,
      list: list,
      read: () => find(_journal.pages[_index].data),
      edit: (change) => _journal.updatePage(_index, (data) {
        final target = find(data);
        if (target != null) change(target);
      }),
    );
    if (action == null) return;
    if (action == 'edit') {
      final text = await _askText(item['text'] as String? ?? '');
      if (text == null) return;
      _journal.updatePage(_index, (data) => find(data)?['text'] = text);
      return;
    }
    if (action == 'remove') {
      _journal.updatePage(_index, (data) {
        data[list] = (data[list] as List? ?? <dynamic>[]).cast<Map>().where((i) => i['id'] != id).toList();
      });
    }
  }

  @override
  void editPage(void Function(Map<String, dynamic> data) change) => _journal.updatePage(_index, change);

  @override
  void editText() => _startWriting();

  /// Writing happens under the page, not on a separate screen: the page stays
  /// visible above the keyboard and shows each letter as it is typed.
  void _startWriting() {
    if (_journal.pages.isEmpty || _journal.saveState == SaveState.conflict) return;
    _noteField.text = _journal.pages[_index].note;
    setState(() => _writing = true);
  }

  void _stopWriting() {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _writing = false);
  }

  @override
  void toggleListItem(String list, Object id) {
    _journal.updatePage(_index, (data) {
      for (final item in (data[list] as List? ?? const []).cast<Map>()) {
        if (item['id'] == id) item['done'] = item['done'] != true;
      }
    });
  }

  // ----- actions -----

  Future<void> _addPhoto() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery, requestFullMetadata: false);
    if (picked == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await _journal.addPhoto(_index, picked.path);
    } catch (error) {
      if (mounted) _snack(friendlyError(context, error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addSticker() async {
    final value = await showStickerSheet(context);
    if (value == null) return;
    _journal.updatePage(_index, (data) {
      final page = JournalPage(id: '', data: data);
      final placed = (data['placed'] as List?) ?? <dynamic>[];
      placed.add({
        'id': JournalPage.nextId(page.stickers),
        'value': value,
        'x': 40 + (placed.length % 4) * 8,
        'y': 18 + (placed.length % 4) * 6,
        'rotation': placed.length.isEven ? -6 : 6,
        'size': 52,
        'z': JournalPage.nextZ(page),
        'kind': 'sticker',
      });
      data['placed'] = placed;
    });
  }

  Future<String?> _askText(String initial) {
    // Not disposed here: the dialog is still animating out when the future completes.
    final controller = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.t('Free text')),
        content: TextField(
          key: const ValueKey('free-text-field'),
          controller: controller,
          autofocus: true,
          maxLines: 4,
          minLines: 1,
          maxLength: 280,
          textCapitalization: TextCapitalization.sentences,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(context.t('Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(context, controller.text), child: Text(context.t('Done'))),
        ],
      ),
    );
  }

  Future<void> _addFreeText() async {
    final text = await _askText('');
    if (text == null || text.trim().isEmpty) return;
    _journal.updatePage(_index, (data) {
      final page = JournalPage(id: '', data: data);
      final texts = (data['freeTexts'] as List?) ?? <dynamic>[];
      texts.add({
        'id': JournalPage.nextId(page.freeTexts),
        'text': text,
        'x': 28,
        'y': 42,
        'rotation': 0,
        'size': 18,
        'z': JournalPage.nextZ(page),
      });
      data['freeTexts'] = texts;
    });
  }

  /// Shares the open page as a picture. The person chooses where it goes in
  /// the system share sheet; nothing is uploaded by the app.
  Future<void> _sharePage() async {
    final boundary = _captureKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) return;
    final failed = context.t('The page could not be exported.');
    final caption = context.t('A page from my Scraply journal');
    setState(() => _busy = true);
    try {
      final image = await boundary.toImage(pixelRatio: 3);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (data == null) throw StateError('no image');
      final raw = _journal.pages[_index].pageName(_index).replaceAll(RegExp(r'[^A-Za-z0-9ğüşıöçĞÜŞİÖÇ _-]'), '').trim();
      await sharePageImage(data.buffer.asUint8List(), '${raw.isEmpty ? 'page' : raw.replaceAll(' ', '-')}.png', caption);
    } catch (_) {
      if (mounted) _snack(failed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _addPage() {
    final at = _journal.addPage(after: _index);
    _pager.animateToPage(at, duration: Motion.panel, curve: Motion.easeOut);
  }

  /// Adds a page for a day the person picks (yesterday is suggested), placed
  /// after the open page like any new page. The date is stored the same way
  /// as today's pages, so it encrypts and syncs unchanged.
  Future<void> _addPastPage() async {
    final now = DateTime.now();
    final picked = await showPageDatePicker(context, initial: isoDate(DateTime(now.year, now.month, now.day - 1)));
    if (picked == null || !mounted || _journal.saveState == SaveState.conflict) return;
    final at = _journal.addPage(after: _index);
    _journal.updatePage(at, (data) => data['pageDate'] = picked);
    _pager.animateToPage(at, duration: Motion.panel, curve: Motion.easeOut);
  }

  /// Changes the open page's day (also from the writing panel).
  Future<void> _pickPageDate() async {
    if (_index >= _journal.pages.length) return;
    final index = _index;
    final picked = await showPageDatePicker(context, initial: _journal.pages[index].pageDate);
    if (picked == null || !mounted || _journal.saveState == SaveState.conflict) return;
    _journal.updatePage(index, (data) => data['pageDate'] = picked);
  }

  void _moveCurrent(int to) {
    final target = to.clamp(0, _journal.pages.length - 1);
    if (target == _index) return;
    _journal.movePage(_index, target);
    setState(() => _index = target);
    _pager.jumpToPage(target);
  }

  Future<void> _openOrder() async {
    final id = _journal.pages[_index].id;
    await showPageOrderSheet(context, _journal);
    if (!mounted) return;
    final at = _journal.pages.indexWhere((p) => p.id == id);
    if (at >= 0) {
      setState(() => _index = at);
      if (_pager.hasClients) _pager.jumpToPage(at);
    }
  }

  Future<void> _deletePage() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.t('Delete page')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(context.t('Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(context.t('Delete'))),
        ],
      ),
    );
    if (ok != true) return;
    _journal.deletePage(_index);
    setState(() => _index = _index.clamp(0, _journal.pages.length - 1));
  }

  Future<void> _resolveConflict({required bool keepBoth}) async {
    setState(() => _busy = true);
    try {
      if (keepBoth) {
        final copy = await _journal.keepBothVersions(context.t('Separate copy'));
        if (mounted) _snack('${context.t('Saved')}: ${copy.title}');
      } else {
        await _journal.discardDraftAndReload();
      }
      if (mounted) setState(() => _index = 0);
      if (_pager.hasClients) _pager.jumpToPage(0);
    } catch (error) {
      if (mounted) _snack(friendlyError(context, error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _snack(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _journal,
      builder: (context, _) {
        final pages = _journal.pages;
        final loading = _journal.saveState == SaveState.loading && pages.isEmpty;
        final conflict = _journal.saveState == SaveState.conflict;
        if (_index >= pages.length && pages.isNotEmpty) _index = pages.length - 1;
        return Scaffold(
          backgroundColor: AppColorsDesk.of(context),
          appBar: AppBar(
            backgroundColor: AppColorsDesk.of(context),
            title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(widget.board ? context.t('Vision board') : widget.book.title, maxLines: 1, overflow: TextOverflow.ellipsis),
              _SaveStatus(journal: _journal),
            ]),
            actions: _reading
                ? [
                    IconButton(
                      tooltip: context.t('Share page as image'),
                      icon: const Icon(Icons.ios_share),
                      onPressed: _busy ? null : _sharePage,
                    ),
                    IconButton(
                      key: const ValueKey('exit-reading'),
                      tooltip: context.t('Back to editing'),
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () => setState(() => _reading = false),
                    ),
                  ]
                : [
              if (!widget.board) IconButton(tooltip: context.t('Add page'), icon: const Icon(Icons.note_add_outlined), onPressed: loading ? null : _addPage),
              PopupMenuButton<String>(
                onSelected: (v) => switch (v) {
                  'delete' => _deletePage(),
                  'earlier' => _moveCurrent(_index - 1),
                  'later' => _moveCurrent(_index + 1),
                  'order' => _openOrder(),
                  'settings' => showPageEditSheet(context, _journal, _index),
                  'past' => _addPastPage(),
                  'reading' => setState(() => _reading = true),
                  'share' => _sharePage(),
                  _ => null,
                },
                itemBuilder: (context) => [
                  PopupMenuItem(value: 'settings', enabled: !conflict, child: Text(context.t('Edit page'))),
                  PopupMenuItem(value: 'reading', child: Text(context.t('Reading mode'))),
                  PopupMenuItem(value: 'share', enabled: !_busy, child: Text(context.t('Share page as image'))),
                  if (!widget.board) ...[
                    PopupMenuItem(
                      key: const ValueKey('add-past-page'),
                      value: 'past',
                      enabled: !conflict,
                      child: Text(context.t('Add a page for an earlier day')),
                    ),
                    PopupMenuItem(value: 'earlier', enabled: !conflict && _index > 0, child: Text(context.t('Move earlier'))),
                    PopupMenuItem(value: 'later', enabled: !conflict && _index < pages.length - 1, child: Text(context.t('Move later'))),
                    PopupMenuItem(value: 'order', enabled: !conflict && pages.length > 1, child: Text(context.t('Page order'))),
                    PopupMenuItem(value: 'delete', enabled: pages.length > 1, child: Text(context.t('Delete page'))),
                  ],
                ],
              ),
            ],
          ),
          body: SafeArea(
            top: false,
            child: Column(children: [
              if (conflict) _ConflictBanner(busy: _busy, onResolve: _resolveConflict),
              if (!conflict && _journal.message != null && _journal.saveState != SaveState.saving)
                Padding(
                  padding: const EdgeInsets.fromLTRB(Space.s2, 0, Space.s2, Space.s1),
                  child: Row(children: [
                    Expanded(child: InlineMessage(text: context.t(_journal.message!), isError: _journal.saveState == SaveState.error)),
                    const SizedBox(width: Space.s1),
                    TextButton(onPressed: _journal.retry, child: Text(context.t('Try again'))),
                  ]),
                ),
              if (_journal.assetProgress != null)
                LinearProgressIndicator(value: _journal.assetProgress!.done / _journal.assetProgress!.total),
              Expanded(
                child: loading
                    ? const Center(child: CircularProgressIndicator())
                    : LayoutBuilder(builder: (context, area) {
                        if (!_writing) _pageAreaHeight = area.maxHeight;
                        final fixed = _writing && _pageAreaHeight != null && _pageAreaHeight! > area.maxHeight ? _pageAreaHeight : null;
                        final pager = PageView.builder(
                        controller: _pager,
                        physics: _drawing ? const NeverScrollableScrollPhysics() : null,
                        itemCount: pages.length,
                        onPageChanged: (i) => setState(() {
                          _index = i;
                          _writing = false;
                        }),
                        itemBuilder: (context, i) => PageTurn(
                          pager: _pager,
                          index: i,
                          current: _index,
                          child: Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: Space.s2, vertical: Space.s1),
                            child: RepaintBoundary(
                              key: i == _index ? _captureKey : null,
                              child: PaperPage(
                              key: i == _index ? const ValueKey('journal-page') : null,
                              page: pages[i],
                              index: i,
                              host: this,
                              editable: !conflict && !_drawing && !_reading,
                              overlay: _drawing && i == _index ? DrawingOverlay(session: _pen) : null,
                              ),
                            ),
                          ),
                        ),
                        ),
                      );
                        // While writing the keyboard shrinks the area: keep the page at its
                        // normal size and let the area scroll instead.
                        return SingleChildScrollView(
                          key: const ValueKey('page-fixed-scroll'),
                          physics: fixed == null ? const NeverScrollableScrollPhysics() : null,
                          child: SizedBox(height: fixed ?? area.maxHeight, child: pager),
                        );
                      }),
              ),
              if (!widget.board && !loading && !_drawing && !_writing) _PageIndicator(index: _index, count: pages.length, pager: _pager),
              if (!loading && _reading)
                const SizedBox(height: Space.s1)
              else if (!loading && _drawing)
                DrawingBar(session: _pen, onDone: () => _toggleDrawing(false))
              else if (!loading && _writing)
                _WritingPanel(
                  controller: _noteField,
                  page: pages[_index],
                  onStyle: (k, v) => _journal.updatePage(_index, (d) => d[k] = v),
                  onChanged: (v) => _journal.updatePage(_index, (d) => d['note'] = v),
                  onSettings: () => showPageEditSheet(context, _journal, _index),
                  onDate: _pickPageDate,
                  onDone: _stopWriting,
                )
              else if (!loading)
                _Toolbar(
                  enabled: !conflict && !_busy,
                  onWrite: _startWriting,
                  onPhoto: _addPhoto,
                  onSticker: _addSticker,
                  onText: _addFreeText,
                  onDraw: () => _toggleDrawing(true),
                  onArea: () => showAddAreaSheet(context, _journal, _index),
                ),
            ]),
          ),
        );
      },
    );
  }
}

/// The desk colour behind the page (web `--desk`).
abstract final class AppColorsDesk {
  static Color of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? AppPalette.dark.desk : AppPalette.light.desk;
}

class _SaveStatus extends StatelessWidget {
  const _SaveStatus({required this.journal});

  final JournalController journal;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (icon, label) = switch (journal.saveState) {
      SaveState.loading => (Icons.cloud_download_outlined, '…'),
      SaveState.saved => (Icons.cloud_done_outlined, context.t('Saved')),
      SaveState.saving => (Icons.cloud_upload_outlined, context.t('Saving…')),
      SaveState.offline => (Icons.cloud_off_outlined, context.t('Offline: changes are safe on this phone')),
      SaveState.conflict || SaveState.error => (Icons.error_outline, context.t('Not saved')),
    };
    return Semantics(
      liveRegion: true,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: Sizes.iconSm, color: theme.colorScheme.onSurfaceVariant),
        const SizedBox(width: Space.half),
        Flexible(child: Text(label, style: theme.textTheme.bodySmall, overflow: TextOverflow.ellipsis)),
      ]),
    );
  }
}

class _ConflictBanner extends StatelessWidget {
  const _ConflictBanner({required this.busy, required this.onResolve});

  final bool busy;
  final Future<void> Function({required bool keepBoth}) onResolve;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(Space.s2, 0, Space.s2, Space.s1),
      padding: const EdgeInsets.all(Space.s2),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: theme.colorScheme.error.withValues(alpha: .5)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(context.t('Keep both versions'), style: theme.textTheme.titleSmall),
        const SizedBox(height: Space.half),
        Text(context.t('This journal changed on another device or tab. Your draft is safe here. Save it as a separate journal to keep both versions.'),
            style: theme.textTheme.bodyMedium),
        const SizedBox(height: Space.s1_5),
        FilledButton(
          onPressed: busy ? null : () => onResolve(keepBoth: true),
          child: Text(context.t('Save draft as a separate journal')),
        ),
        const SizedBox(height: Space.s1),
        OutlinedButton(
          onPressed: busy ? null : () => onResolve(keepBoth: false),
          child: Text(context.t('Discard my draft and open cloud version')),
        ),
      ]),
    );
  }
}

class _PageIndicator extends StatelessWidget {
  const _PageIndicator({required this.index, required this.count, required this.pager});

  final int index;
  final int count;
  final PageController pager;

  @override
  Widget build(BuildContext context) {
    void go(int to) => pager.animateToPage(to, duration: Motion.panel, curve: Motion.easeOut);
    return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      IconButton(
        tooltip: '‹',
        icon: const Icon(Icons.chevron_left),
        onPressed: index > 0 ? () => go(index - 1) : null,
      ),
      Text('${context.t('Page')} ${index + 1} / $count', style: Theme.of(context).textTheme.labelLarge),
      IconButton(
        tooltip: '›',
        icon: const Icon(Icons.chevron_right),
        onPressed: index < count - 1 ? () => go(index + 1) : null,
      ),
    ]);
  }
}

class _Toolbar extends StatelessWidget {
  const _Toolbar({required this.enabled, required this.onWrite, required this.onPhoto, required this.onSticker, required this.onText, required this.onDraw, required this.onArea});

  final bool enabled;
  final VoidCallback onWrite;
  final VoidCallback onPhoto;
  final VoidCallback onSticker;
  final VoidCallback onText;
  final VoidCallback onDraw;
  final VoidCallback onArea;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget item(IconData icon, String label, VoidCallback onTap, {Key? key}) => Expanded(
          child: InkWell(
            key: key,
            onTap: enabled ? onTap : null,
            borderRadius: BorderRadius.circular(Radii.control),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: Sizes.controlLg + Space.s1),
              child: Opacity(
                opacity: enabled ? 1 : .4,
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(icon, size: Sizes.iconLg, color: theme.colorScheme.primary),
                  const SizedBox(height: Space.half),
                  FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1, style: theme.textTheme.labelMedium)),
                ]),
              ),
            ),
          ),
        );
    return Container(
      margin: const EdgeInsets.fromLTRB(Space.s2, 0, Space.s2, Space.s1),
      padding: const EdgeInsets.symmetric(vertical: Space.half, horizontal: Space.s1),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(Radii.sheet),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Row(children: [
        item(Icons.edit_note_rounded, context.t('Write'), onWrite, key: const ValueKey('write-note')),
        item(Icons.add_photo_alternate_outlined, context.t('Add photo'), onPhoto),
        item(Icons.emoji_emotions_outlined, context.t('Add sticker'), onSticker, key: const ValueKey('add-sticker')),
        item(Icons.text_fields, context.t('Add text'), onText, key: const ValueKey('add-free-text')),
        item(Icons.draw_outlined, context.t('Draw'), onDraw, key: const ValueKey('start-drawing')),
        item(Icons.dashboard_customize_outlined, context.t('Add area'), onArea, key: const ValueKey('add-area')),
      ]),
    );
  }
}

/// The note field docked under the page while writing, with the style
/// options (font, size, ink) in plain view and a labelled "more" button.
///
/// The field uses the full width of the panel: on phones the old layout put a
/// 96 px Done button beside it, which left only about half the screen for the
/// text. Done now sits in the top row next to the fonts.
class _WritingPanel extends StatelessWidget {
  const _WritingPanel({
    required this.controller,
    required this.page,
    required this.onChanged,
    required this.onStyle,
    required this.onSettings,
    required this.onDate,
    required this.onDone,
  });

  final TextEditingController controller;
  final JournalPage page;
  final ValueChanged<String> onChanged;
  final void Function(String key, Object value) onStyle;
  final VoidCallback onSettings;
  final VoidCallback onDate;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final size = page.fontSize.round().clamp(12, 34);
    final ink = parseHexColor(page.textColor, PaperColors.defaultInk);
    // Never taller than most of what is left above the keyboard: on a small
    // phone the panel scrolls instead of pushing the page away completely.
    final media = MediaQuery.of(context);
    final room = media.size.height - media.viewInsets.bottom - media.padding.top - Sizes.topbar;
    final maxPanelHeight = room > 0 ? room * .72 : double.infinity;
    Widget sizeButton(String key, IconData icon, String tip, int next) =>
        IconButton.outlined(
          key: ValueKey(key),
          tooltip: tip,
          visualDensity: VisualDensity.compact,
          icon: Icon(icon, size: Sizes.iconMd),
          onPressed: next < 12 || next > 34
              ? null
              : () => onStyle('fontSize', next),
        );
    return Container(
      margin: const EdgeInsets.fromLTRB(Space.s1, 0, Space.s1, Space.s1),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(Radii.sheet),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxPanelHeight),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(Space.s1),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 40,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          for (final f in pageFonts)
                            Padding(
                              padding: const EdgeInsets.only(right: Space.s1),
                              child: ChoiceChip(
                                key: ValueKey('quick-font-$f'),
                                label: Text(
                                  context.t(pageFontLabels[f]!),
                                  style: inkStyle(f, 16, scheme.onSurface, height: 1.2),
                                ),
                                selected:
                                    page.font == f ||
                                    (!pageFonts.contains(page.font) && f == 'hand'),
                                onSelected: (_) => onStyle('font', f),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: Space.s1),
                  FilledButton.icon(
                    key: const ValueKey('writing-done'),
                    onPressed: onDone,
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.control)),
                      padding: const EdgeInsets.symmetric(horizontal: Space.s1_5),
                    ),
                    icon: const Icon(Icons.check, size: Sizes.iconMd),
                    label: Text(context.t('Done')),
                  ),
                ],
              ),
              const SizedBox(height: Space.s1),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: Space.s1_5, vertical: Space.s1),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest.withValues(alpha: .5),
                  borderRadius: BorderRadius.circular(Radii.control),
                  border: Border.all(color: scheme.outlineVariant),
                ),
                child: TextField(
                  key: const ValueKey('page-writing'),
                  controller: controller,
                  autofocus: true,
                  minLines: 3,
                  maxLines: 6,
                  keyboardType: TextInputType.multiline,
                  textCapitalization: TextCapitalization.sentences,
                  style: theme.textTheme.bodyLarge,
                  decoration: InputDecoration(
                    hintText: context.t('Write on the page…'),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                  ),
                  onChanged: onChanged,
                ),
              ),
              const SizedBox(height: Space.s1),
              Row(
                children: [
                  sizeButton(
                    'quick-size-down',
                    Icons.remove,
                    context.t('Smaller'),
                    size - 2,
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Space.s1),
                    child: Text(
                      '$size',
                      key: const ValueKey('quick-size'),
                      style: theme.textTheme.labelLarge,
                    ),
                  ),
                  sizeButton(
                    'quick-size-up',
                    Icons.add,
                    context.t('Larger'),
                    size + 2,
                  ),
                  const SizedBox(width: Space.s1),
                  Expanded(
                    child: SizedBox(
                      height: 40,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          for (final c in PaperColors.inks)
                            Semantics(
                              label: colorToHex(c),
                              button: true,
                              child: GestureDetector(
                                key: ValueKey('quick-ink-${colorToHex(c)}'),
                                onTap: () => onStyle('textColor', colorToHex(c)),
                                child: Container(
                                  width: 40,
                                  alignment: Alignment.center,
                                  color: Colors.transparent,
                                  child: Container(
                                    width: 26,
                                    height: 26,
                                    decoration: BoxDecoration(
                                      color: c,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: ink == c
                                            ? scheme.primary
                                            : scheme.outlineVariant,
                                        width: ink == c ? 3 : 1,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Space.s1),
              // Own full-width row so the extra options are easy to find. The
              // page's day sits here too, for writing about an earlier day.
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: OutlinedButton.icon(
                      key: const ValueKey('writing-date'),
                      onPressed: onDate,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(Sizes.controlLg),
                        padding: const EdgeInsets.symmetric(horizontal: Space.s1),
                      ),
                      icon: const Icon(Icons.event_outlined, size: Sizes.iconMd),
                      label: Text(
                        formatPageDate(context, page.pageDate),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  const SizedBox(width: Space.s1),
                  Expanded(
                    flex: 3,
                    child: OutlinedButton.icon(
                      key: const ValueKey('writing-settings'),
                      onPressed: onSettings,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(Sizes.controlLg),
                        padding: const EdgeInsets.symmetric(horizontal: Space.s1),
                      ),
                      icon: const Icon(Icons.tune, size: Sizes.iconMd),
                      label: Text(
                        context.t('Page settings'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
