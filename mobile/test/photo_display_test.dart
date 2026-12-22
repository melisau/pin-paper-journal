// Placed photos keep the picture's own proportions and can be framed.
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pin_paper/core/l10n.dart';
import 'package:pin_paper/core/theme/app_theme.dart';
import 'package:pin_paper/data/journal_page.dart';
import 'package:pin_paper/features/journal/paper_page.dart';
import 'package:pin_paper/features/journal/photo_frame.dart';

class _Host implements PageHost {
  _Host(this.bytes);
  final Uint8List bytes;
  @override
  Future<Uint8List?> photoBytes(Map<String, dynamic> photo) async => bytes;
  @override
  void transformObject(String list, Object id, double x, double y, double turnDegrees, double sizeFactor) {}
  @override
  void selectObject(String list, Map<String, dynamic> item) {}
  @override
  void editText() {}
  @override
  void editPicture() {}
  @override
  void toggleListItem(String list, Object id) {}
  @override
  void editPage(void Function(Map<String, dynamic> data) change) {}
}

Future<Uint8List> png(int w, int h) async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawRect(Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()), ui.Paint()..color = const Color(0xFFCC7788));
  final image = await recorder.endRecording().toImage(w, h);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

void main() {
  Future<double> aspectOf(WidgetTester tester, Map<String, dynamic> photo, int w, int h) async {
    await tester.pumpWidget(const SizedBox());
    final bytes = await tester.runAsync(() => png(w, h));
    final page = JournalPage.first().copyWith((d) => d['photos'] = [photo]);
    await tester.runAsync(() async {
      await tester.pumpWidget(L10n(
        language: AppLanguage.en,
        child: MaterialApp(theme: AppTheme.light(), home: Scaffold(body: PaperPage(page: page, index: 0, host: _Host(bytes!)))),
      ));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pump();
    final box = find.descendant(of: find.byType(PaperPage), matching: find.byType(AspectRatio));
    return tester.widget<AspectRatio>(box.last).aspectRatio;
  }

  Map<String, dynamic> photo({String shape = 'square', bool framed = true, String? frameStyle}) => {
        'id': 1, 'assetId': 'a', 'x': 20, 'y': 20, 'rotation': 0, 'framed': framed, 'z': 1, 'size': 180, 'shape': shape,
        'frameStyle': ?frameStyle,
      };

  testWidgets('a portrait photo stays portrait, a landscape one landscape, a square one square', (tester) async {
    expect(await aspectOf(tester, photo(), 300, 600), closeTo(.5, .01));
    expect(await aspectOf(tester, photo(), 600, 300), closeTo(2, .01));
    expect(await aspectOf(tester, photo(), 400, 400), closeTo(1, .01));
  });

  testWidgets('round and wavy shapes are square cut-outs', (tester) async {
    expect(await aspectOf(tester, photo(shape: 'round'), 300, 600), 1);
    expect(await aspectOf(tester, photo(shape: 'wavy'), 600, 300), 1);
  });

  test('frame style: no frame, the classic one by default, or a chosen look', () {
    expect(photoFrameStyle(photo(framed: false)), isNull);
    expect(photoFrameStyle(photo()), 'polaroid');
    expect(photoFrameStyle(photo(frameStyle: 'tape')), 'tape');
    expect(photoFrameStyle(photo(frameStyle: 'unknown-from-the-web')), 'polaroid');
    expect(photoFrameStyle(photo(framed: false, frameStyle: 'film')), isNull);
  });
}
