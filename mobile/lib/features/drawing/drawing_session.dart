/// State of the drawing mode: pen choice, strokes waiting to be merged into
/// the page image, and a short undo history.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import 'drawing_raster.dart';

class DrawingSession extends ChangeNotifier {
  DrawingSession({required this.read, required this.write, required this.onError});

  /// Current `drawingData` of the open page.
  final String? Function() read;

  /// Stores a new `drawingData` (null removes it) on the open page.
  final void Function(String? drawing) write;
  final void Function(Object error) onError;

  PenType pen = PenType.brush;
  Color color = penPalette.first;
  double fontSize = 18;

  /// Strokes drawn but not yet merged into the page image; still shown live.
  final List<Stroke> pending = [];
  Stroke? current;
  final List<String?> _undo = [];
  bool _flushing = false;

  bool get canUndo => _undo.isNotEmpty && pending.isEmpty && !_flushing;
  bool get hasDrawing => read() != null || pending.isNotEmpty;

  void setPen(PenType value) {
    pen = value;
    notifyListeners();
  }

  void setColor(Color value) {
    color = value;
    if (pen == PenType.eraser) pen = PenType.brush;
    notifyListeners();
  }

  void begin(Offset p) {
    current = Stroke(pen: pen, color: color, points: [p], fontSize: fontSize);
    notifyListeners();
  }

  void extend(Offset p) {
    final c = current;
    if (c == null) return;
    current = c.withPoint(p);
    notifyListeners();
  }

  void end() {
    final c = current;
    current = null;
    if (c == null) return;
    pending.add(c);
    notifyListeners();
    _flush();
  }

  void cancel() {
    current = null;
    notifyListeners();
  }

  Future<void> _flush() async {
    if (_flushing) return;
    _flushing = true;
    try {
      while (pending.isNotEmpty) {
        final batch = List<Stroke>.of(pending);
        final before = read();
        try {
          final next = await compositeDrawing(before, batch);
          _undo.add(before);
          if (_undo.length > 12) _undo.removeAt(0);
          write(next);
        } catch (error) {
          onError(error);
        }
        pending.removeRange(0, batch.length);
        notifyListeners();
      }
    } finally {
      _flushing = false;
      notifyListeners();
    }
  }

  void undo() {
    if (!canUndo) return;
    write(_undo.removeLast());
    notifyListeners();
  }

  void eraseAll() {
    if (!hasDrawing) return;
    _undo.add(read());
    if (_undo.length > 12) _undo.removeAt(0);
    pending.clear();
    write(null);
    notifyListeners();
  }

  /// Forget history when another page is opened.
  void resetHistory() {
    _undo.clear();
    pending.clear();
    current = null;
    notifyListeners();
  }
}
