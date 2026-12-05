import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n.dart';
import '../../core/theme/tokens.dart';
import 'drawing_raster.dart';
import 'drawing_session.dart';

/// Catches pen/finger input over the page and shows the strokes that are
/// not yet part of the saved image.
class DrawingOverlay extends StatelessWidget {
  const DrawingOverlay({super.key, required this.session});

  final DrawingSession session;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final size = Size(box.maxWidth, box.maxHeight);
      Offset norm(Offset p) => Offset((p.dx / size.width).clamp(0, 1), (p.dy / size.height).clamp(0, 1));
      int? active;
      return Listener(
        key: const ValueKey('drawing-surface'),
        behavior: HitTestBehavior.opaque,
        onPointerDown: (e) {
          if (active != null) return;
          if (e.kind == PointerDeviceKind.mouse && e.buttons != kPrimaryButton) return;
          active = e.pointer;
          session.begin(norm(e.localPosition));
        },
        onPointerMove: (e) {
          if (e.pointer == active) session.extend(norm(e.localPosition));
        },
        onPointerUp: (e) {
          if (e.pointer != active) return;
          active = null;
          session.end();
        },
        onPointerCancel: (e) {
          if (e.pointer != active) return;
          active = null;
          session.cancel();
        },
        child: ListenableBuilder(
          listenable: session,
          builder: (context, _) => CustomPaint(
            size: size,
            painter: _LiveStrokes([...session.pending, if (session.current != null) session.current!]),
          ),
        ),
      );
    });
  }
}

class _LiveStrokes extends CustomPainter {
  _LiveStrokes(this.strokes);

  final List<Stroke> strokes;

  @override
  void paint(Canvas canvas, Size size) {
    for (final stroke in strokes) {
      paintStroke(canvas, stroke, size, preview: true);
    }
  }

  @override
  bool shouldRepaint(_LiveStrokes old) => true;
}

/// Pen types, ink colours, undo, erase all and done, replacing the normal
/// toolbar while drawing.
class DrawingBar extends StatelessWidget {
  const DrawingBar({super.key, required this.session, required this.onDone});

  final DrawingSession session;
  final VoidCallback onDone;

  static const _pens = <(PenType, String, IconData)>[
    (PenType.fine, 'Fine liner', Icons.edit_outlined),
    (PenType.pencil, 'Pencil', Icons.create_outlined),
    (PenType.highlighter, 'Highlighter', Icons.border_color_outlined),
    (PenType.brush, 'Brush', Icons.brush_outlined),
    (PenType.eraser, 'Eraser', Icons.auto_fix_normal_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) => Container(
        margin: const EdgeInsets.fromLTRB(Space.s2, 0, Space.s2, Space.s1),
        padding: const EdgeInsets.symmetric(vertical: Space.s1, horizontal: Space.s1),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(Radii.sheet),
          border: Border.all(color: theme.colorScheme.outlineVariant),
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            for (final (pen, label, icon) in _pens)
              Expanded(
                child: Tooltip(
                  message: context.t(label),
                  child: InkWell(
                    key: ValueKey('pen-${pen.name}'),
                    borderRadius: BorderRadius.circular(Radii.control),
                    onTap: () => session.setPen(pen),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: Sizes.touchTarget),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(Radii.control),
                        color: session.pen == pen ? theme.colorScheme.primaryContainer : null,
                      ),
                      child: Icon(icon,
                          size: Sizes.iconLg,
                          semanticLabel: context.t(label),
                          color: session.pen == pen ? theme.colorScheme.onPrimaryContainer : theme.colorScheme.onSurfaceVariant),
                    ),
                  ),
                ),
              ),
          ]),
          const SizedBox(height: Space.half),
          Row(children: [
            Expanded(
              child: Wrap(alignment: WrapAlignment.center, children: [
                for (final c in penPalette)
                  Semantics(
                    button: true,
                    selected: session.color == c && session.pen != PenType.eraser,
                    label: '${context.t('Ink')} #${c.toARGB32().toRadixString(16).substring(2)}',
                    child: InkResponse(
                      key: ValueKey('ink-${c.toARGB32().toRadixString(16)}'),
                      onTap: () => session.setColor(c),
                      radius: 22,
                      child: SizedBox(
                        width: Sizes.touchTarget - 8,
                        height: Sizes.touchTarget - 8,
                        child: Center(
                          child: Container(
                            width: 24,
                            height: 24,
                            decoration: BoxDecoration(
                              color: c,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: session.color == c && session.pen != PenType.eraser ? theme.colorScheme.primary : theme.colorScheme.outlineVariant,
                                width: session.color == c && session.pen != PenType.eraser ? 3 : 1,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ]),
            ),
          ]),
          Row(children: [
            IconButton(
              key: const ValueKey('drawing-undo'),
              tooltip: context.t('Undo'),
              icon: const Icon(Icons.undo),
              onPressed: session.canUndo ? session.undo : null,
            ),
            IconButton(
              key: const ValueKey('drawing-erase-all'),
              tooltip: context.t('Erase all'),
              icon: const Icon(Icons.delete_sweep_outlined),
              onPressed: session.hasDrawing ? () => _confirmErase(context) : null,
            ),
            const Spacer(),
            FilledButton(key: const ValueKey('drawing-done'), onPressed: onDone, child: Text(context.t('Done'))),
          ]),
        ]),
      ),
    );
  }

  Future<void> _confirmErase(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.t('Erase all')),
        content: Text(context.t('Erase the whole drawing on this page? You can undo this right after.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(context.t('Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(context.t('Erase all'))),
        ],
      ),
    );
    if (ok == true) session.eraseAll();
  }
}
