import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle, rootBundle;
import 'package:share_plus/share_plus.dart';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n.dart';
import '../../core/theme/ink_fonts.dart';
import '../../core/theme/tokens.dart';
import '../../data/journal_page.dart';
import '../../data/page_picture.dart';
import '../../data/page_templates.dart';
import '../../state/journal_controller.dart';
import '../../state/session_controller.dart';
import '../../widgets/brand_header.dart';
import '../drawing/drawing_overlay.dart';
import '../drawing/drawing_session.dart';
import 'add_area_sheet.dart';
import 'object_sheet.dart';
import 'page_binding.dart';
import 'page_curl.dart';
import 'page_date_picker.dart';
import 'page_edit_sheet.dart';
import 'page_order_sheet.dart';
import 'page_picture_view.dart';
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
  final _grip = TurnGrip();
  int _index = 0;
  bool _busy = false;
  bool _drawing = false;

  /// Key of the photo, sticker or note held for editing; the page stays put meanwhile.
  String? _picked;
  bool _reading = false;
  bool _writing = false;
  final _noteField = TextEditingController();

  /// Height of the open page editor as a share of the screen (0 while it is closed), so the page can be fitted into
  /// the space above it and stay in view as a live preview.
  final _editSheet = ValueNotifier<double>(0);
  final _pageAreaKey = GlobalKey();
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
    _editSheet.dispose();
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
    if (action == 'fill') {
      final index = _index, bytes = await _journal.photoBytes(item);
      final ink = bytes == null ? null : await captionInk(bytes);
      _journal.updatePage(index, (data) => fillPageWith(data, id as Object, ink: ink));
      return;
    }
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

  /// Writing opens a full-height sheet in the page's own paper, font and ink,
  /// like a notes app: what is typed stays in view above the keyboard, and the
  /// style options sit in one slim bar instead of a panel over half the screen.
  void _startWriting() {
    if (_journal.pages.isEmpty || _journal.saveState == SaveState.conflict) return;
    _noteField.text = _journal.pages[_index].note;
    setState(() {
      _writing = true;
      _picked = null;
    });
  }

  void _stopWriting() {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _writing = false);
  }

  @override
  void editPicture() => _openPicture();

  /// The page as one picture: choose it, move it, give it a title or take it away.
  Future<void> _openPicture() async {
    if (_journal.pages.isEmpty || _journal.saveState == SaveState.conflict) return;
    final index = _index;
    final choice = await showPagePictureSheet(
      context,
      read: () => _journal.pages[index],
      edit: (change) => _journal.updatePage(index, change),
      load: _journal.photoBytes,
      onReady: (id, ink) async {
        try {
          final data = await rootBundle.load('assets/pictures/$id.webp');
          await _journal.setPagePicture(index, bytes: Uint8List.sublistView(data), ink: ink);
        } catch (error) {
          if (mounted) _snack(friendlyError(context, error));
        }
      },
    );
    if (!mounted) return;
    switch (choice) {
      case PictureChoice.own:
        final picked = await ImagePicker().pickImage(source: ImageSource.gallery, requestFullMetadata: false);
        if (picked == null || !mounted) return;
        setState(() => _busy = true);
        try {
          await _journal.setPagePicture(index, path: picked.path);
        } catch (error) {
          if (mounted) _snack(friendlyError(context, error));
        } finally {
          if (mounted) setState(() => _busy = false);
        }
      case PictureChoice.loosen:
        _journal.updatePage(index, loosenPagePicture);
      case PictureChoice.remove:
        _journal.updatePage(index, removePagePicture);
      case null:
        break;
    }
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
    _turnTo(at);
  }

  /// Turns to a page the way a hand would, lifting the bottom corner.
  void _turnTo(int page) {
    _grip.byItself(MediaQuery.sizeOf(context).width / pageAspectRatio);
    _pager.animateToPage(page, duration: Motion.pageTurn, curve: Curves.easeInOut);
  }

  /// Width of the strip at each side of the page that turns it when dragged.
  /// Wide enough for a thumb, and clear of the Android back-gesture zone: the
  /// first part of the screen edge belongs to the system.
  static const _edgeStrip = 44.0;

  void _edgeDrag(DragUpdateDetails d) {
    if (!_pager.hasClients) return;
    final position = _pager.position;
    position.jumpTo((position.pixels - d.delta.dx).clamp(position.minScrollExtent, position.maxScrollExtent));
  }

  void _edgeDragEnd(DragEndDetails d) {
    if (!_pager.hasClients) return;
    final width = _pager.position.viewportDimension, page = _pager.page ?? _index.toDouble();
    // A fling, or a drag past a third of the page, turns; otherwise it falls back.
    final v = d.velocity.pixelsPerSecond.dx;
    int target;
    if (v < -400) {
      target = page.ceil();
    } else if (v > 400) {
      target = page.floor();
    } else if ((page - _index).abs() * width > width / 3) {
      target = page > _index ? _index + 1 : _index - 1;
    } else {
      target = _index;
    }
    _pager.animateToPage(target.clamp(0, _journal.pages.length - 1), duration: Motion.pageTurn, curve: Curves.easeOut);
  }

  /// Remembers at which height of the page the finger came down.
  void _holdPage(Offset at) {
    final area = _pageAreaKey.currentContext?.size;
    if (area == null) return;
    final room = bindingRoom.deflateSize(area), height = math.min(room.height, room.width / pageAspectRatio);
    _grip.press(at.dy - bindingRoom.top - (room.height - height) / 2, height);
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
    _turnTo(at);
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

  Future<void> _openPageEditor() => showPageEditSheet(context, _journal, _index, extent: _editSheet);

  /// How much of the page area the page editor covers, so the page can shrink into the part still in view. A small
  /// strip is always left for the page, however far the editor is pulled up.
  double _coveredByEditor(double extent) {
    final box = _pageAreaKey.currentContext?.findRenderObject() as RenderBox?;
    if (extent <= 0 || box == null || !box.hasSize) return 0;
    final sheetTop = MediaQuery.sizeOf(context).height * (1 - extent);
    final areaBottom = box.localToGlobal(Offset(0, box.size.height)).dy;
    return (areaBottom - sheetTop).clamp(0, math.max(0, box.size.height - 120)).toDouble();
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
        return PopScope(
          // Back while writing closes the writing sheet, not the journal.
          canPop: !_writing,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && _writing) _stopWriting();
          },
          child: DecoratedBox(
          decoration: DeskColors.of(context),
          child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            foregroundColor: DeskColors.text,
            iconTheme: const IconThemeData(color: DeskColors.text),
            actionsIconTheme: const IconThemeData(color: DeskColors.text),
            titleTextStyle: Theme.of(context).appBarTheme.titleTextStyle?.copyWith(color: DeskColors.text),
            systemOverlayStyle: SystemUiOverlayStyle.light,
            title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(widget.board ? context.t('Vision board') : widget.book.title, maxLines: 1, overflow: TextOverflow.ellipsis),
              _SaveStatus(journal: _journal),
            ]),
            actions: _writing && !loading
                ? [
                    Padding(
                      padding: const EdgeInsets.only(right: Space.s1),
                      child: FilledButton.tonalIcon(
                        key: const ValueKey('writing-done'),
                        onPressed: _stopWriting,
                        icon: const Icon(Icons.check, size: Sizes.iconMd),
                        label: Text(context.t('Done')),
                      ),
                    ),
                  ]
                : _reading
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
                  'settings' => _openPageEditor(),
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
                Container(
                  margin: const EdgeInsets.fromLTRB(Space.s2, 0, Space.s2, Space.s1),
                  padding: const EdgeInsets.all(Space.half),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    borderRadius: BorderRadius.circular(Radii.card),
                  ),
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
                    // While the page editor is open the page (or the
                    // writing sheet) shrinks into the space above it, so
                    // every change can be seen as it is made.
                    : SizedBox.expand(
                        key: _pageAreaKey,
                        child: ValueListenableBuilder<double>(
                          valueListenable: _editSheet,
                          builder: (context, extent, area) => Padding(
                            key: const ValueKey('page-preview-area'),
                            padding: EdgeInsets.only(bottom: _coveredByEditor(extent)),
                            child: area,
                          ),
                          child: Stack(fit: StackFit.expand, children: [
                        // Kept in the tree while writing so the open page and
                        // its position are still there when writing ends.
                        Offstage(
                          offstage: _writing,
                          child: Stack(fit: StackFit.expand, children: [
                          Center(
                            child: Padding(
                              padding: bindingRoom,
                              child: AspectRatio(
                                aspectRatio: pageAspectRatio,
                                child: PageBinding(cover: coverEdgeColor(widget.book)),
                              ),
                            ),
                          ),
                          // The finger holds the page where it touches it; the pager itself only follows sideways.
                          Listener(
                            onPointerDown: (e) => _holdPage(e.localPosition),
                            onPointerMove: (e) => _grip.drag(e.localDelta.dy),
                            child: PageView.builder(
                            controller: _pager,
                            // Pages turn only from the edge strips, never from a drag on the page itself.
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: pages.length,
                            onPageChanged: (i) => setState(() {
                              _index = i;
                              _writing = false;
                              _picked = null;
                            }),
                            itemBuilder: (context, i) => PageTurn(
                              pager: _pager,
                              index: i,
                              current: _index,
                              grip: _grip,
                              turningPaper: i > 0 ? _paperOf(pages[i - 1]) : PaperColors.defaultPaper,
                              padding: bindingRoom,
                              aspectRatio: pageAspectRatio,
                              child: RepaintBoundary(
                                key: i == _index ? _captureKey : null,
                                child: PaperPage(
                                  key: i == _index ? const ValueKey('journal-page') : null,
                                  page: pages[i],
                                  index: i,
                                  host: this,
                                  editable: !conflict && !_drawing && !_reading,
                                  picked: i == _index ? _picked : null,
                                  onPick: (key) => setState(() => _picked = key),
                                  overlay: _drawing && i == _index ? DrawingOverlay(session: _pen) : null,
                                  corner: i < pages.length - 1 && !_drawing && _picked == null
                                      ? PageCorner(paper: _paperOf(pages[i]), under: _paperOf(pages[i + 1]), onTurn: () => _turnTo(i + 1))
                                      : null,
                                ),
                              ),
                            ),
                          ),
                          ),
                          if (!_drawing && _picked == null && !_reading && pages.length > 1)
                            for (final left in const [true, false])
                              Positioned(
                                left: left ? 0 : null,
                                right: left ? null : 0,
                                top: 0,
                                bottom: 0,
                                width: _edgeStrip,
                                child: GestureDetector(
                                  key: ValueKey(left ? 'edge-left' : 'edge-right'),
                                  behavior: HitTestBehavior.translucent,
                                  onHorizontalDragUpdate: _edgeDrag,
                                  onHorizontalDragEnd: _edgeDragEnd,
                                  onHorizontalDragCancel: () => _edgeDragEnd(DragEndDetails()),
                                ),
                              ),
                          ]),
                        ),
                        if (_writing && _index < pages.length)
                          Positioned.fill(
                            child: _WritingSheet(
                              controller: _noteField,
                              page: pages[_index],
                              index: _index,
                              readOnly: conflict,
                              onChanged: (v) => _journal.updatePage(_index, (d) => d['note'] = v),
                              onDate: _pickPageDate,
                              host: this,
                            ),
                          ),
                      ]),
                        ),
                      ),
              ),
              if (!widget.board && !loading && !_drawing && !_writing)
                Opacity(
                  opacity: _picked == null ? 1 : 0,
                  child: IgnorePointer(ignoring: _picked != null, child: _PageIndicator(index: _index, count: pages.length, onGo: _turnTo)),
                ),
              if (!loading && _reading)
                const SizedBox(height: Space.s1)
              else if (!loading && _drawing)
                DrawingBar(session: _pen, onDone: () => _toggleDrawing(false))
              else if (!loading && _writing)
                _WritingToolbar(
                  page: pages[_index],
                  onStyle: (k, v) => _journal.updatePage(_index, (d) => d[k] = v),
                  onSettings: () => _openPageEditor(),
                  onDate: _pickPageDate,
                )
              else if (!loading)
                // The toolbar keeps its room while an object is held, so the page does not shift under the finger.
                Stack(children: [
                  Opacity(
                    opacity: _picked == null ? 1 : 0,
                    child: IgnorePointer(
                      ignoring: _picked != null,
                      child: _Toolbar(
                  enabled: !conflict && !_busy,
                  onWrite: _startWriting,
                  onPhoto: _addPhoto,
                  onSticker: _addSticker,
                  onText: _addFreeText,
                  onDraw: () => _toggleDrawing(true),
                    // The picture sheet opens once the area sheet is on its way out.
                  onArea: () => showAddAreaSheet(
                    context,
                    _journal,
                    _index,
                    onPicture: () => WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted) _openPicture();
                    }),
                  ),
                )
                    ),
                  ),
                  if (_picked != null) Positioned.fill(child: _HoldBar(onDone: () => setState(() => _picked = null))),
                ]),
            ]),
          ),
          ),
          ),
        );
      },
    );
  }

  static Color _paperOf(JournalPage page) => parseHexColor(page.paperColor, PaperColors.defaultPaper);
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
        Icon(icon, size: Sizes.iconSm, color: DeskColors.muted),
        const SizedBox(width: Space.half),
        Flexible(child: Text(label, style: theme.textTheme.bodySmall?.copyWith(color: DeskColors.muted), overflow: TextOverflow.ellipsis)),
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
  const _PageIndicator({required this.index, required this.count, required this.onGo});

  final int index;
  final int count;
  final ValueChanged<int> onGo;

  @override
  Widget build(BuildContext context) {
    final style = IconButton.styleFrom(foregroundColor: DeskColors.text, disabledForegroundColor: DeskColors.text.withValues(alpha: .35));
    return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      IconButton(
        style: style,
        tooltip: '‹',
        icon: const Icon(Icons.chevron_left),
        onPressed: index > 0 ? () => onGo(index - 1) : null,
      ),
      Text('${context.t('Page')} ${index + 1} / $count', style: Theme.of(context).textTheme.labelLarge?.copyWith(color: DeskColors.text)),
      IconButton(
        style: style,
        tooltip: '›',
        icon: const Icon(Icons.chevron_right),
        onPressed: index < count - 1 ? () => onGo(index + 1) : null,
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
                  // Same small size for every label; long ones ("Fotoğraf ekle")
                  // wrap onto a second line instead of shrinking and touching
                  // their neighbours.
                  SizedBox(
                    height: 30,
                    child: Text(
                      label,
                      maxLines: 2,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium?.copyWith(fontSize: 11, height: 1.15),
                    ),
                  ),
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

/// The writing surface: a full-height sheet in the page's own paper colour,
/// font and ink, with the page name, day and title at the top and the text
/// typed straight under them. It scrolls as a whole, so the line being written
/// stays in view above the keyboard (like a phone's notes app).
class _WritingSheet extends StatefulWidget {
  const _WritingSheet({
    required this.controller,
    required this.page,
    required this.index,
    required this.onChanged,
    required this.onDate,
    required this.host,
    this.readOnly = false,
  });

  final PageHost host;
  final TextEditingController controller;
  final JournalPage page;
  final int index;
  final ValueChanged<String> onChanged;
  final VoidCallback onDate;
  final bool readOnly;

  @override
  State<_WritingSheet> createState() => _WritingSheetState();
}

class _WritingSheetState extends State<_WritingSheet> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  /// A tap on the empty paper below the text continues at the end.
  void _writeAtEnd() {
    if (widget.readOnly) return;
    final text = widget.controller.text;
    widget.controller.selection = TextSelection.collapsed(offset: text.length);
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final page = widget.page;
    final paper = parseHexColor(page.paperColor, PaperColors.defaultPaper);
    final ink = parseHexColor(page.textColor, PaperColors.defaultInk);
    final dark = paper.computeLuminance() < .2;
    const sheet = BorderRadius.horizontal(left: Radius.circular(2), right: Radius.circular(pageCornerRadius));
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.s1, 0, Space.s1, Space.s1),
      child: DecoratedBox(
        key: const ValueKey('writing-sheet'),
        decoration: BoxDecoration(
          color: paper,
          borderRadius: sheet,
          boxShadow: const [BoxShadow(color: Color(0x2924362D), blurRadius: 16, offset: Offset(0, 4))],
        ),
        child: ClipRRect(
          borderRadius: sheet,
          // The page as it looks in the book: its paper, lines, grain and
          // the same text layout, so writing happens on the page itself.
          child: LayoutBuilder(builder: (context, box) {
            final w = box.maxWidth, scale = math.max(.8, w / journalDesignWidth);
            final header = TextStyle(fontSize: 12 * scale * 1.2, color: ink.withValues(alpha: .7), letterSpacing: 1.2);
            final lineHeight = 32 * scale;
            final writing = inkStyle(page.font, page.fontSize * scale, ink).copyWith(height: lineHeight / (page.fontSize * scale));
            return Stack(fit: StackFit.expand, children: [
              const PaperSurface(),
              Positioned(
                right: 14,
                bottom: 6,
                child: IgnorePointer(
                  child: ValueListenableBuilder<TextEditingValue>(
                    valueListenable: widget.controller,
                    builder: (context, value, _) => Text(
                      context.t('{count} characters').replaceAll('{count}', '${value.text.characters.length}'),
                      key: const ValueKey('writing-count'),
                      style: TextStyle(fontSize: 11, color: ink.withValues(alpha: .5)),
                    ),
                  ),
                ),
              ),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _writeAtEnd,
                child: SingleChildScrollView(
                  key: const ValueKey('writing-scroll'),
                  padding: EdgeInsets.zero,
                  child: CustomPaint(
                    painter: PaperPatternPainter(page.pattern, scale, dark: dark),
                    child: Stack(children: [
                      // Placed photos and stickers, faded so the writing stays easy to read.
                      Positioned(
                        left: 0,
                        right: 0,
                        top: 0,
                        child: Opacity(
                          opacity: .3,
                          child: IgnorePointer(
                            child: PaperPage(page: page, index: widget.index, host: widget.host, editable: false, objectsOnly: true),
                          ),
                        ),
                      ),
                      ConstrainedBox(
                      constraints: BoxConstraints(minHeight: box.maxHeight),
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(w * .09, w * .075, w * .065, Space.s3),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(children: [
                              Flexible(
                                child: Text(
                                  displayPageName(context, page.pageName(widget.index)).toUpperCase(),
                                  style: header,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const Spacer(),
                              InkWell(
                                key: const ValueKey('writing-sheet-date'),
                                onTap: widget.readOnly ? null : widget.onDate,
                                borderRadius: BorderRadius.circular(Radii.control),
                                child: Row(mainAxisSize: MainAxisSize.min, children: [
                                  Icon(Icons.event_outlined, size: Sizes.iconSm, color: header.color),
                                  const SizedBox(width: Space.half),
                                  Text(formatPageDate(context, page.pageDate), style: header.copyWith(letterSpacing: 0)),
                                ]),
                              ),
                            ]),
                            SizedBox(height: 10 * scale),
                            Text(context.t(page.title), style: inkStyle('serif', 30 * scale, ink, weight: FontWeight.w600, height: 1.2)),
                            SizedBox(height: 12 * scale),
                            // At least as tall as the paper left below the title, so a
                            // tap anywhere on the empty page puts the cursor in the text.
                            ConstrainedBox(
                              constraints: BoxConstraints(minHeight: math.max(0, box.maxHeight - 140)),
                              child: TextField(
                                key: const ValueKey('page-writing'),
                                controller: widget.controller,
                                focusNode: _focus,
                                autofocus: !widget.readOnly,
                                readOnly: widget.readOnly,
                                maxLines: null,
                                keyboardType: TextInputType.multiline,
                                textCapitalization: TextCapitalization.sentences,
                                style: writing,
                                cursorColor: ink,
                                scrollPadding: const EdgeInsets.all(Space.s4),
                                // No box around the text: it is written straight on the paper.
                                decoration: InputDecoration(
                                  hintText: context.t('Write on the page…'),
                                  hintStyle: writing.copyWith(color: ink.withValues(alpha: .4)),
                                  border: InputBorder.none,
                                  enabledBorder: InputBorder.none,
                                  focusedBorder: InputBorder.none,
                                  disabledBorder: InputBorder.none,
                                  filled: false,
                                  isDense: true,
                                  contentPadding: EdgeInsets.zero,
                                ),
                                onChanged: widget.onChanged,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    ]),
                  ),
                ),
              ),
            ]);
          }),
        ),
      ),
    );
  }
}

/// Shown while an object is held: its size and turn are changed with two
/// fingers or the corner handle, and Done lets the page turn again.
class _HoldBar extends StatelessWidget {
  const _HoldBar({required this.onDone});

  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      key: const ValueKey('hold-bar'),
      margin: const EdgeInsets.fromLTRB(Space.s2, 0, Space.s2, Space.s1),
      padding: const EdgeInsets.symmetric(vertical: Space.s1, horizontal: Space.s2),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(Radii.sheet),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Row(children: [
        Expanded(child: Text(context.t('Drag to move, pinch or use the corner handle to resize and turn.'), style: theme.textTheme.bodySmall)),
        const SizedBox(width: Space.s1),
        FilledButton.icon(onPressed: onDone, icon: const Icon(Icons.check), label: Text(context.t('Done'))),
      ]),
    );
  }
}

enum _ToolStrip { none, fonts, inks }

/// One slim bar above the keyboard while writing. Font and ink open a single
/// row of choices just above it, so the keyboard stays open and the written
/// text stays in view; size changes in place; the day and the full page
/// settings are one tap each.
class _WritingToolbar extends StatefulWidget {
  const _WritingToolbar({required this.page, required this.onStyle, required this.onSettings, required this.onDate});

  final JournalPage page;
  final void Function(String key, Object value) onStyle;
  final VoidCallback onSettings;
  final VoidCallback onDate;

  @override
  State<_WritingToolbar> createState() => _WritingToolbarState();
}

class _WritingToolbarState extends State<_WritingToolbar> {
  _ToolStrip _open = _ToolStrip.none;

  void _toggle(_ToolStrip strip) => setState(() => _open = _open == strip ? _ToolStrip.none : strip);

  @override
  Widget build(BuildContext context) {
    final page = widget.page;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final size = page.fontSize.round().clamp(12, 34);
    final ink = parseHexColor(page.textColor, PaperColors.defaultInk);
    final font = pageFonts.contains(page.font) ? page.font : 'hand';

    Widget sizeButton(String key, IconData icon, String tip, int next) => IconButton(
      key: ValueKey(key),
      tooltip: tip,
      visualDensity: VisualDensity.compact,
      icon: Icon(icon, size: Sizes.iconMd),
      onPressed: next < 12 || next > 34 ? null : () => widget.onStyle('fontSize', next),
    );

    Widget toggle(String key, String tip, _ToolStrip strip, Widget child) => IconButton(
      key: ValueKey(key),
      tooltip: tip,
      isSelected: _open == strip,
      visualDensity: VisualDensity.compact,
      style: IconButton.styleFrom(backgroundColor: _open == strip ? scheme.secondaryContainer : null),
      onPressed: () => _toggle(strip),
      icon: child,
    );

    final strip = switch (_open) {
      _ToolStrip.none => const SizedBox(width: double.infinity),
      _ToolStrip.fonts => SizedBox(
        height: Sizes.controlLg,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: Space.s1, vertical: Space.half),
          children: [
            for (final f in pageFonts)
              Padding(
                padding: const EdgeInsets.only(right: Space.s1),
                child: ChoiceChip(
                  key: ValueKey('quick-font-$f'),
                  label: Text(context.t(pageFontLabels[f]!), style: inkStyle(f, 16, scheme.onSurface, height: 1.2)),
                  selected: font == f,
                  onSelected: (_) => widget.onStyle('font', f),
                ),
              ),
          ],
        ),
      ),
      _ToolStrip.inks => SizedBox(
        height: Sizes.controlLg,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: Space.s1),
          children: [
            for (final c in PaperColors.inks)
              Semantics(
                label: colorToHex(c),
                button: true,
                selected: ink == c,
                child: GestureDetector(
                  key: ValueKey('quick-ink-${colorToHex(c)}'),
                  onTap: () => widget.onStyle('textColor', colorToHex(c)),
                  child: Container(
                    width: Sizes.controlLg,
                    alignment: Alignment.center,
                    color: Colors.transparent,
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: c,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: ink == c ? scheme.primary : scheme.outlineVariant,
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
    };

    return Material(
      key: const ValueKey('writing-toolbar'),
      color: scheme.surface,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Divider(height: 1, color: scheme.outlineVariant),
          AnimatedSize(duration: Motion.fast, curve: Motion.easeOut, alignment: Alignment.bottomCenter, child: strip),
          SizedBox(
            height: Sizes.controlLg + Space.half,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                toggle(
                  'writing-fonts',
                  context.t('Font'),
                  _ToolStrip.fonts,
                  Text('Aa', style: inkStyle(font, 18, scheme.onSurface, height: 1)),
                ),
                sizeButton('quick-size-down', Icons.remove, context.t('Smaller'), size - 2),
                Text('$size', key: const ValueKey('quick-size'), style: theme.textTheme.labelLarge),
                sizeButton('quick-size-up', Icons.add, context.t('Larger'), size + 2),
                toggle(
                  'writing-inks',
                  context.t('Ink'),
                  _ToolStrip.inks,
                  Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: ink,
                      shape: BoxShape.circle,
                      border: Border.all(color: scheme.outlineVariant),
                    ),
                  ),
                ),
                IconButton(
                  key: const ValueKey('writing-date'),
                  tooltip: context.t('Page date'),
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.event_outlined, size: Sizes.iconLg),
                  onPressed: widget.onDate,
                ),
                IconButton(
                  key: const ValueKey('writing-settings'),
                  tooltip: context.t('Page settings'),
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.tune, size: Sizes.iconLg),
                  onPressed: widget.onSettings,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
