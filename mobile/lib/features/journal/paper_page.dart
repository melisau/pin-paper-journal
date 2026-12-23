/// Draws one journal page. Positions are percentages of the page box and
/// sizes are relative to the web's 560 px design width, so a page looks the
/// same on a phone and in the browser (lib/journal-layout.ts).
library;

import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show HapticFeedback;
import 'package:material_ui/material_ui.dart';

import '../../core/l10n.dart';
import '../../core/theme/ink_fonts.dart';
import '../../core/theme/tokens.dart';
import '../../data/journal_page.dart';
import '../../data/page_picture.dart';
import '../../data/page_templates.dart';
import 'page_binding.dart';
import 'page_curl.dart';
import 'page_picture_view.dart';
import 'photo_frame.dart';
import 'template_cards.dart';

const journalDesignWidth = 560.0;
const pageAspectRatio = 7 / 10;

double photoSizePercent(num size) => math.min(75, math.max(14, size / journalDesignWidth * 100)).toDouble();

/// What the page needs from the open journal.
abstract interface class PageHost {
  Future<Uint8List?> photoBytes(Map<String, dynamic> photo);
  /// One drag/pinch/twist gesture finished: new position (percent of the page),
  /// turn in degrees added to the current rotation, and a size factor.
  void transformObject(String list, Object id, double x, double y, double turnDegrees, double sizeFactor);
  void selectObject(String list, Map<String, dynamic> item);
  void editText();

  /// The page is one picture and was tapped.
  void editPicture();
  void toggleListItem(String list, Object id);

  /// Edits the open page's data (template fields).
  void editPage(void Function(Map<String, dynamic> data) change);
}

class PaperPage extends StatelessWidget {
  const PaperPage({super.key, required this.page, required this.index, required this.host, this.editable = true, this.overlay, this.corner, this.picked, this.onPick, this.objectsOnly = false});

  final JournalPage page;
  final int index;
  final PageHost host;
  final bool editable;

  /// Drawn above everything and given all touches (drawing mode).
  final Widget? overlay;

  /// Lifted corner at the bottom right, below photos and stickers so they stay easy to grab.
  final Widget? corner;

  /// The object held for editing (key like `photos-3`): it moves, resizes and
  /// turns while the page itself stays put. Null when nothing is held.
  final String? picked;
  final void Function(String? key)? onPick;

  /// Only the placed photos, stickers and notes, on no paper: faded behind the writing sheet.
  final bool objectsOnly;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: pageAspectRatio,
      child: LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth, h = box.maxHeight, scale = w / journalDesignWidth;
        final paper = parseHexColor(page.paperColor, PaperColors.defaultPaper);
        final picture = pagePicture(page);
        final ink = parseHexColor(picture?.ink ?? page.textColor, PaperColors.defaultInk);
        final dark = paper.computeLuminance() < .2;
        final objects = <({num z, Widget child})>[
          for (final photo in loosePhotos(page))
            (z: photo['z'] as num? ?? 0, child: _photo(context, photo, w, h)),
          for (final sticker in page.stickers)
            (z: sticker['z'] as num? ?? 0, child: _sticker(sticker, w, h, scale)),
          for (final text in page.freeTexts)
            (z: text['z'] as num? ?? 0, child: _freeText(text, w, h, scale, ink)),
        ]..sort((a, b) => a.z.compareTo(b.z));
        const sheet = BorderRadius.horizontal(left: Radius.circular(2), right: Radius.circular(pageCornerRadius));
        return DecoratedBox(
          decoration: BoxDecoration(color: objectsOnly ? null : paper, borderRadius: sheet),
          child: ClipRRect(
            borderRadius: sheet,
            child: Stack(children: [
              if (objectsOnly) ...[
                for (final o in objects) o.child,
              ] else ...[
              if (picture == null)
                Positioned.fill(child: CustomPaint(painter: PaperPatternPainter(page.pattern, scale, dark: dark)))
              else
                Positioned.fill(
                  child: GestureDetector(
                    key: const ValueKey('page-picture'),
                    onTap: editable ? host.editPicture : null,
                    child: PagePictureView(picture: picture, load: () => host.photoBytes(picture.photo)),
                  ),
                ),
              const Positioned.fill(child: PaperSurface()),
              if (page.drawingData != null) Positioned.fill(child: IgnorePointer(child: _drawing(page.drawingData!))),
              if (picture != null) ...[
                if (picture.caption != 'none')
                  PictureCaption(page: page, picture: picture, width: w, height: h, onTap: editable ? host.editPicture : null),
              ] else ...[
              Positioned(
                left: w * .09,
                right: w * .065,
                top: w * .075,
                child: _Writing(page: page, index: index, scale: scale, ink: ink, onTap: editable ? host.editText : null),
              ),
              if (page.template == 'todo') _todo(context, w, h, scale, ink),
              if (const {'habit', 'mood', 'weekly'}.contains(page.template)) _template(context, w, h, scale, ink),
              if (page.joysVisible && page.joys.isNotEmpty) _joys(context, w, h, scale),
              ],
              if (corner != null)
                Positioned(right: 0, bottom: 0, width: math.max(44, w * .11), height: math.max(44, w * .11), child: corner!),
              for (final o in objects) o.child,
              if (picture == null && page.template == 'vision') ..._visionBoard(context, w, h, scale),
              if (overlay != null) Positioned.fill(child: overlay!),
              ],
            ]),
          ),
        );
      }),
    );
  }

  Widget _drawing(String dataUrl) {
    final comma = dataUrl.indexOf(',');
    try {
      return Image.memory(base64.decode(dataUrl.substring(comma + 1)), fit: BoxFit.fill, gaplessPlayback: true);
    } catch (_) {
      return const SizedBox.shrink();
    }
  }

  Widget _positioned({
    required String list,
    required Map<String, dynamic> item,
    required double w,
    required double h,
    double? width,
    required Widget child,
  }) {
    return _MovableObject(
      key: ValueKey('$list-${item['id']}'),
      x: numOr(item['x'], 0) / 100 * w,
      y: numOr(item['y'], 0) / 100 * h,
      width: width,
      rotation: numOr(item['rotation'], 0),
      movable: editable && item['locked'] != true,
      picked: picked == '$list-${item['id']}',
      onPick: (on) => onPick?.call(on ? '$list-${item['id']}' : null),
      onTap: editable ? () => host.selectObject(list, item) : null,
      onTransformed: (dx, dy, turn, factor) => host.transformObject(
        list,
        item['id'] as Object,
        (numOr(item['x'], 0) + dx / w * 100).clamp(0, 95).toDouble(),
        (numOr(item['y'], 0) + dy / h * 100).clamp(0, 95).toDouble(),
        turn,
        factor,
      ),
      child: child,
    );
  }

  Widget _photo(BuildContext context, Map<String, dynamic> photo, double w, double h) {
    final width = photoSizePercent(numOr(photo['size'], 180)) / 100 * w;
    final shape = photo['shape'] as String? ?? 'square';
    final radius = switch (shape) { 'round' => width, 'soft' => width * .12, 'wavy' => width * .22, _ => 2.0 };
    final style = photoFrameStyle(photo);
    // Round and wavy shapes are square cut-outs; every other shape keeps the
    // picture's own proportions (portrait stays portrait, landscape stays landscape).
    Widget image = _PhotoBytes(photo: photo, host: host, square: shape == 'round' || shape == 'wavy');
    image = ClipRRect(borderRadius: BorderRadius.circular(radius), child: image);
    if (style != null) image = PhotoFrame(style: style, width: width, round: shape == 'round', child: image);
    return _positioned(list: 'photos', item: photo, w: w, h: h, width: width, child: image);
  }

  Widget _sticker(Map<String, dynamic> sticker, double w, double h, double scale) {
    final size = numOr(sticker['size'], 52) * scale;
    final opacity = numOr(sticker['opacity'], 1).clamp(0, 1).toDouble();
    final child = sticker['kind'] == 'tape'
        ? Container(
            width: size * 2.2,
            height: size * .55,
            color: const Color(0xFFE8D9B0).withValues(alpha: .75),
          )
        : Text(sticker['value'] as String? ?? '', style: TextStyle(fontSize: size, height: 1));
    return _positioned(
      list: 'placed',
      item: sticker,
      w: w,
      h: h,
      child: KeyedSubtree(key: const ValueKey('placed-sticker'), child: Opacity(opacity: opacity, child: child)),
    );
  }

  Widget _freeText(Map<String, dynamic> text, double w, double h, double scale, Color ink) => _positioned(
        list: 'freeTexts',
        item: text,
        w: w,
        h: h,
        width: w * .6,
        child: Text(
          text['text'] as String? ?? '',
          style: _inkStyle(page.font, numOr(text['size'], 18) * scale, ink),
        ),
      );

  Rect _templateRect(double w, double h) {
    final l = page.data['templateLayout'];
    final m = l is Map ? l : const {};
    return Rect.fromLTWH(numOr(m['x'], 12) / 100 * w, numOr(m['y'], 31) / 100 * h, numOr(m['width'], 79) / 100 * w,
        numOr(m['height'], 57) / 100 * h);
  }

  Widget _templateCard(BuildContext context, double w, double h, double scale, Color ink, List<Widget> children) {
    final rect = _templateRect(w, h);
    final background = page.data['templateBackground'] != false;
    return _MovableCard(
      rect: rect,
      movable: editable && page.data['templateLocked'] != true,
      onChanged: (r) => host.editPage((d) => d['templateLayout'] = {
            'x': double.parse((r.left / w * 100).clamp(0, 70).toStringAsFixed(1)),
            'y': double.parse((r.top / h * 100).clamp(0, 80).toStringAsFixed(1)),
            'width': double.parse((r.width / w * 100).clamp(30, 95).toStringAsFixed(1)),
            'height': double.parse((r.height / h * 100).clamp(15, 80).toStringAsFixed(1)),
          }),
      child: Container(
        padding: EdgeInsets.all(16 * scale),
        decoration: BoxDecoration(
          color: background ? Colors.white.withValues(alpha: .7) : null,
          border: Border.all(color: parseHexColor(page.data['templateBorderColor'], PaperColors.templateBorder)),
          borderRadius: BorderRadius.circular(12 * scale),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(context.t(page.templateTitle), style: inkStyle('serif', 22 * scale, ink, weight: FontWeight.w700)),
          SizedBox(height: 8 * scale),
          ...children,
        ]),
      ),
    );
  }

  Widget _todo(BuildContext context, double w, double h, double scale, Color ink) => _templateCard(context, w, h, scale, ink, [
        for (final item in page.todoItems)
          _CheckRow(
            text: item['text'] as String? ?? '',
            done: item['done'] == true,
            style: _inkStyle(page.font, page.fontSize * scale, ink),
            scale: scale,
            onTap: editable ? () => host.toggleListItem('todoItems', item['id'] as Object) : null,
          ),
      ]);

  Widget _template(BuildContext context, double w, double h, double scale, Color ink) {
    final PageEdit? edit = editable ? host.editPage : null;
    final title = context.t(page.templateTitle);
    final body = switch (page.template) {
      'habit' => HabitGrid(data: page.data, scale: scale, ink: ink, edit: edit, title: title),
      'mood' => MoodTracker(data: page.data, scale: scale, ink: ink, edit: edit, title: title),
      _ => WeeklyPlan(data: page.data, scale: scale, ink: ink, edit: edit),
    };
    return _templateCard(context, w, h, scale, ink, [Expanded(child: ClipRect(child: body))]);
  }

  /// The vision board has no card: every goal is a note that sits anywhere on
  /// the page and can be dragged, so the whole sheet is usable.
  List<Widget> _visionBoard(BuildContext context, double w, double h, double scale) {
    final goals = visionGoals(page.data);
    final PageEdit? edit = editable ? host.editPage : null;
    final full = goals.length >= maxVisionGoals;
    return [
      for (final (i, goal) in goals.indexed)
        _MovableObject(
          key: ValueKey('vision-goal-${goal['id']}'),
          x: visionGoalSpot(goal, i).x / 100 * w,
          y: visionGoalSpot(goal, i).y / 100 * h,
          width: w * visionGoalWidth(goal) / 100,
          rotation: 0,
          movable: edit != null,
          picked: picked == 'vision-goal-${goal['id']}',
          onPick: (on) => onPick?.call(on ? 'vision-goal-${goal['id']}' : null),
          onTap: edit == null
              ? null
              : () => showGoalSheet(context, goalId: goal['id'] as num, category: goal['category'] as String, edit: edit, initial: goal),
          onTransformed: (dx, dy, turn, factor) {
            final spot = visionGoalSpot(goal, i);
            edit?.call((d) => updateVisionGoal(d, goal['id'] as num,
                x: (spot.x + dx / w * 100).clamp(0, 95).toDouble(),
                y: (spot.y + dy / h * 100).clamp(0, 95).toDouble(),
                width: factor == 1 ? null : (visionGoalWidth(goal) * factor).clamp(20, 90).toDouble()));
          },
          child: VisionNote(goal: goal, scale: scale * visionGoalWidth(goal) / 42),
        ),
      if (goals.isEmpty && edit == null)
        Positioned(left: w * .09, top: h * .2, child: Text(context.t('No goals yet.'), style: TextStyle(fontSize: 14 * scale * 1.1, color: parseHexColor(page.textColor, PaperColors.defaultInk)))),
      if (edit != null)
        Positioned(
          right: w * .05,
          bottom: h * .03,
          child: ActionChip(
            key: const ValueKey('vision-add'),
            backgroundColor: Colors.white.withValues(alpha: .9),
            label: Text(context.t(full ? 'Board is full' : 'Add goal'), style: TextStyle(fontSize: 13 * scale * 1.2)),
            avatar: const Icon(Icons.add, size: 18),
            onPressed: full ? null : () => addVisionGoalFlow(context, edit),
          ),
        ),
    ];
  }

  Widget _joys(BuildContext context, double w, double h, double scale) {
    final pos = page.joyPosition;
    final textColor = parseHexColor(page.joyTextColor, PaperColors.defaultInk);
    return Positioned(
      left: pos.x / 100 * w,
      top: pos.y / 100 * h,
      width: w * .36,
      child: Transform.rotate(
        angle: 2 * math.pi / 180,
        child: Container(
          padding: EdgeInsets.all(14 * scale),
          decoration: BoxDecoration(
            color: parseHexColor(page.joyColor, PaperColors.joyCard),
            boxShadow: const [BoxShadow(color: Color(0x26000000), blurRadius: 6, offset: Offset(0, 3))],
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(context.t(page.joyTitle), style: inkStyle('hand', 20 * scale, textColor, weight: FontWeight.w700)),
            SizedBox(height: 6 * scale),
            for (final joy in page.joys)
              _CheckRow(
                text: context.t(joy['text'] as String? ?? ''),
                done: joy['done'] == true,
                style: _inkStyle('hand', 16 * scale, textColor),
                scale: scale,
                onTap: editable ? () => host.toggleListItem('joys', joy['id'] as Object) : null,
              ),
          ]),
        ),
      ),
    );
  }
}

TextStyle _inkStyle(String font, double size, Color color) => inkStyle(font, size, color);

class _Writing extends StatelessWidget {
  const _Writing({required this.page, required this.index, required this.scale, required this.ink, this.onTap});

  final JournalPage page;
  final int index;
  final double scale;
  final Color ink;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final header = TextStyle(fontSize: 12 * scale * 1.2, color: ink.withValues(alpha: .7), letterSpacing: 1.2);
    final lineHeight = 32 * scale;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Flexible(child: Text(displayPageName(context, page.pageName(index)).toUpperCase(), style: header, maxLines: 1)),
          const Spacer(),
          Text(page.pageDate, style: header),
        ]),
        SizedBox(height: 10 * scale),
        Text(
          context.t(page.title),
          style: inkStyle('serif', 30 * scale, ink, weight: FontWeight.w600, height: 1.2),
        ),
        SizedBox(height: 12 * scale),
        Text(
          page.note,
          maxLines: page.template == 'free' ? 14 : 4,
          overflow: TextOverflow.fade,
          style: _inkStyle(page.font, page.fontSize * scale, ink).copyWith(height: lineHeight / (page.fontSize * scale)),
        ),
      ]),
    );
  }
}

class _CheckRow extends StatelessWidget {
  const _CheckRow({required this.text, required this.done, required this.style, required this.scale, this.onTap});

  final String text;
  final bool done;
  final TextStyle style;
  final double scale;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final size = (style.fontSize ?? 16) * 1.05;
    return Semantics(
      checked: done,
      label: text,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 2 * scale),
          child: Row(children: [
            Icon(done ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded, size: size, color: style.color),
            SizedBox(width: 6 * scale),
            Expanded(
              child: Text(
                text,
                style: style.copyWith(decoration: done ? TextDecoration.lineThrough : null, height: 1.25),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// A template card: drag with one finger to move, pinch to resize. Taps on
/// the cells inside still work.
class _MovableCard extends StatefulWidget {
  const _MovableCard({required this.rect, required this.movable, required this.onChanged, required this.child});

  final Rect rect;
  final bool movable;
  final void Function(Rect) onChanged;
  final Widget child;

  @override
  State<_MovableCard> createState() => _MovableCardState();
}

class _MovableCardState extends State<_MovableCard> {
  Offset _start = Offset.zero, _drag = Offset.zero;
  double _factor = 1;

  Rect get _live {
    final r = widget.rect;
    final size = Size(r.width * _factor, r.height * _factor);
    return (r.topLeft + _drag) & size;
  }

  @override
  Widget build(BuildContext context) {
    final r = _live;
    return Positioned.fromRect(
      rect: r,
      child: GestureDetector(
        onScaleStart: widget.movable ? (d) => _start = d.focalPoint : null,
        onScaleUpdate: widget.movable
            ? (d) => setState(() {
                  _drag = d.focalPoint - _start;
                  _factor = d.pointerCount > 1 ? d.scale.clamp(.4, 3).toDouble() : 1;
                })
            : null,
        onScaleEnd: widget.movable
            ? (_) {
                final done = _live;
                final moved = _drag != Offset.zero || _factor != 1;
                setState(() {
                  _drag = Offset.zero;
                  _factor = 1;
                });
                if (moved) widget.onChanged(done);
              }
            : null,
        child: widget.child,
      ),
    );
  }
}

class _MovableObject extends StatefulWidget {
  const _MovableObject({
    super.key,
    required this.x,
    required this.y,
    required this.rotation,
    required this.movable,
    this.picked = false,
    this.onPick,
    required this.onTransformed,
    required this.child,
    this.width,
    this.onTap,
  });

  final double x, y, rotation;
  final double? width;
  final bool movable;

  /// Held for editing: shown with a frame and a corner handle, and moved,
  /// pinched and turned without the page turning.
  final bool picked;
  final void Function(bool on)? onPick;

  /// Drag in px, twist in degrees and pinch factor of one finished gesture.
  final void Function(double dx, double dy, double turnDegrees, double factor) onTransformed;
  final VoidCallback? onTap;
  final Widget child;

  @override
  State<_MovableObject> createState() => _MovableObjectState();
}

/// Press and hold to pick an object up. While it is held the page does not
/// turn: one finger moves it, two fingers pinch (resize) and twist (rotate), and
/// the handle in its corner resizes and turns it with one finger. Swiping on
/// an object that is not held still turns the page.
class _MovableObjectState extends State<_MovableObject> {
  Offset _start = Offset.zero;
  Offset _drag = Offset.zero;
  double _turn = 0; // radians
  double _factor = 1;
  bool _lifting = false; // finger still down after the press

  Offset _center = Offset.zero;
  double _grabAngle = 0, _grabDistance = 1;

  bool get _lifted => _lifting || widget.picked;

  void _finish() {
    final drag = _drag, turn = _turn * 180 / math.pi, factor = _factor;
    setState(() {
      _drag = Offset.zero;
      _turn = 0;
      _factor = 1;
      _lifting = false;
    });
    if (drag != Offset.zero || turn != 0 || factor != 1) widget.onTransformed(drag.dx, drag.dy, turn, factor);
  }

  void _grabHandle(Offset at) {
    final box = context.findRenderObject() as RenderBox;
    _center = box.localToGlobal(box.size.center(Offset.zero));
    final v = at - _center;
    _grabAngle = math.atan2(v.dy, v.dx);
    _grabDistance = math.max(1, v.distance);
  }

  void _moveHandle(Offset at) {
    final v = at - _center;
    setState(() {
      _turn = math.atan2(v.dy, v.dx) - _grabAngle;
      _factor = (v.distance / _grabDistance).clamp(.3, 4).toDouble();
    });
  }

  @override
  Widget build(BuildContext context) {
    final held = widget.movable && widget.picked;
    Widget content = widget.child;
    if (held) {
      content = Stack(clipBehavior: Clip.none, children: [
        content,
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(border: Border.all(color: const Color(0xFFB4687A), width: 1.5), borderRadius: BorderRadius.circular(4)),
            ),
          ),
        ),
        Positioned(
          right: 0,
          bottom: 0,
          child: GestureDetector(
            key: const ValueKey('object-handle'),
            behavior: HitTestBehavior.opaque,
            onPanStart: (d) => _grabHandle(d.globalPosition),
            onPanUpdate: (d) => _moveHandle(d.globalPosition),
            onPanEnd: (_) => _finish(),
            onPanCancel: _finish,
            child: Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              child: Container(
                width: 24,
                height: 24,
                decoration: const BoxDecoration(color: Color(0xFFB4687A), shape: BoxShape.circle),
                child: const Icon(Icons.open_with, size: 14, color: Colors.white),
              ),
            ),
          ),
        ),
      ]);
    }
    Widget child = Transform.rotate(angle: widget.rotation * math.pi / 180 + _turn, child: content);
    if (_factor != 1 || _lifted) child = Transform.scale(scale: _factor * (_lifting ? 1.05 : 1), child: child);
    if (_lifting) {
      child = DecoratedBox(
        decoration: const BoxDecoration(boxShadow: [BoxShadow(color: Color(0x40000000), blurRadius: 14, offset: Offset(0, 6))]),
        child: child,
      );
    }
    final movable = widget.movable;
    return Positioned(
      left: widget.x + _drag.dx,
      top: widget.y + _drag.dy,
      width: widget.width,
      child: GestureDetector(
        onTap: widget.onTap,
        onLongPressStart: movable && !widget.picked
            ? (_) {
                HapticFeedback.selectionClick();
                widget.onPick?.call(true);
                setState(() => _lifting = true);
              }
            : null,
        onLongPressMoveUpdate: movable && _lifting ? (d) => setState(() => _drag = d.offsetFromOrigin) : null,
        onLongPressEnd: movable && _lifting ? (_) => _finish() : null,
        onLongPressCancel: movable && _lifting ? () => setState(() => _lifting = false) : null,
        // Only a held object answers to drag and pinch, so a swipe over an
        // object that is not held still turns the page.
        onScaleStart: held ? (d) => _start = d.focalPoint : null,
        onScaleUpdate: held
            ? (d) {
                setState(() {
                  _drag = d.focalPoint - _start;
                  if (d.pointerCount > 1) {
                    _turn = d.rotation;
                    _factor = d.scale.clamp(.3, 4).toDouble();
                  }
                });
              }
            : null,
        onScaleEnd: held ? (_) => _finish() : null,
        child: child,
      ),
    );
  }
}

class _PhotoBytes extends StatefulWidget {
  const _PhotoBytes({required this.photo, required this.host, required this.square});

  final Map<String, dynamic> photo;
  final PageHost host;
  final bool square;

  @override
  State<_PhotoBytes> createState() => _PhotoBytesState();
}

typedef _Decoded = ({Uint8List bytes, double aspect});

class _PhotoBytesState extends State<_PhotoBytes> {
  late Future<_Decoded?> _bytes = _load();

  String? _key(Map<String, dynamic> p) => (p['assetId'] ?? p['pendingUpload']) as String?;

  Future<_Decoded?> _load() async {
    final bytes = await widget.host.photoBytes(widget.photo);
    if (bytes == null) return null;
    var aspect = 4 / 3;
    try {
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      if (frame.image.height > 0) aspect = frame.image.width / frame.image.height;
      frame.image.dispose();
      codec.dispose();
    } catch (_) {}
    return (bytes: bytes, aspect: aspect.clamp(.25, 4).toDouble());
  }

  @override
  void didUpdateWidget(_PhotoBytes old) {
    super.didUpdateWidget(old);
    // An upload swaps pendingUpload for assetId; the bytes are the same.
    if (_key(old.photo) != _key(widget.photo) && old.photo['pendingUpload'] == null) {
      _bytes = _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_Decoded?>(
      future: _bytes,
      builder: (context, snap) {
        final data = snap.data;
        if (data != null) {
          return AspectRatio(
            aspectRatio: widget.square ? 1 : data.aspect,
            child: Image.memory(data.bytes, fit: BoxFit.cover, gaplessPlayback: true, semanticLabel: 'Journal memory'),
          );
        }
        final failed = snap.hasError || snap.connectionState == ConnectionState.done;
        return AspectRatio(
          aspectRatio: widget.square ? 1 : 4 / 3,
          child: failed
              ? Tooltip(
                  message: context.t('Photo could not be opened'),
                  child: Container(color: const Color(0xFFE9E4DC), child: const Icon(Icons.broken_image_outlined)),
                )
              : Container(color: const Color(0xFFEFEBE4)),
        );
      },
    );
  }
}

/// Lined, dotted and grid paper, scaled from the web's 32 px rhythm.
class PaperPatternPainter extends CustomPainter {
  PaperPatternPainter(this.pattern, this.scale, {required this.dark});

  final String pattern;
  final double scale;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final step = 32 * scale;
    final line = Paint()
      ..color = (dark ? const Color(0xFF3A3F45) : const Color(0xFFCFDDE0))
      ..strokeWidth = math.max(.6, scale);
    switch (pattern) {
      case 'lined':
        for (var y = step * 5; y < size.height; y += step) {
          canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
        }
      case 'dots':
        final dot = Paint()..color = line.color;
        for (var y = step; y < size.height; y += step) {
          for (var x = step; x < size.width; x += step) {
            canvas.drawCircle(Offset(x, y), math.max(1, 1.4 * scale), dot);
          }
        }
      case 'cork':
        final speck = Paint()..color = const Color(0xFFA9835A).withValues(alpha: .35);
        var seed = 7;
        for (var i = 0; i < size.width * size.height / (260 * scale * scale); i++) {
          seed = (seed * 1103515245 + 12345) & 0x7fffffff;
          final x = seed % 1000 / 1000 * size.width;
          seed = (seed * 1103515245 + 12345) & 0x7fffffff;
          final y = seed % 1000 / 1000 * size.height;
          canvas.drawCircle(Offset(x, y), (.8 + seed % 3 * .5) * scale, speck);
        }
      case 'grid':
        for (var y = step; y < size.height; y += step) {
          canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
        }
        for (var x = step; x < size.width; x += step) {
          canvas.drawLine(Offset(x, 0), Offset(x, size.height), line);
        }
      default:
        break;
    }
  }

  @override
  bool shouldRepaint(PaperPatternPainter old) => old.pattern != pattern || old.scale != scale || old.dark != dark;
}
