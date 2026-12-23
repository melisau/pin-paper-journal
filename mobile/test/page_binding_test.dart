import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pin_paper/features/journal/page_binding.dart';

void main() {
  const key = ValueKey('book');

  Future<Color Function(int x, int y)> picture(WidgetTester tester) async {
    final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
    late int width;
    final pixels = (await tester.runAsync(() async {
      final image = await boundary.toImage();
      width = image.width;
      return image.toByteData(format: ui.ImageByteFormat.rawRgba);
    }))!;
    return (x, y) {
      final i = (y * width + x) * 4;
      return Color.fromARGB(pixels.getUint8(i + 3), pixels.getUint8(i), pixels.getUint8(i + 1), pixels.getUint8(i + 2));
    };
  }

  Widget book(Color cover) => MaterialApp(
        home: Center(
          child: RepaintBoundary(
            key: key,
            child: Padding(
              padding: const EdgeInsets.all(30),
              child: SizedBox(width: 200, height: 280, child: PageBinding(cover: cover)),
            ),
          ),
        ),
      );

  void onePixelPerPoint(WidgetTester tester) {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  Future<void> load(WidgetTester tester) async {
    for (var i = 0; i < 50 && !tester.widget<SnapshotWidget>(find.byType(SnapshotWidget)).controller.allowSnapshotting; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    expect(tester.widget<SnapshotWidget>(find.byType(SnapshotWidget)).controller.allowSnapshotting, isTrue);
  }

  void expectBook(Color Function(int x, int y) at, {required bool Function(Color c) cover}) {
    const sheet = Color(0xFFEFE6D3), edge = Color(0xFFCFC2A9);
    expect(at(130, 170), sheet, reason: 'one whole sheet under the page');
    expect(at(233, 170), edge, reason: 'the pages below stick out on the right');
    expect(cover(at(27, 170)), isTrue, reason: 'cover on the left');
    expect(cover(at(235, 170)), isTrue, reason: 'cover on the right');
    expect(cover(at(130, 26)), isTrue, reason: 'cover above');
  }

  bool green(Color c) => c.a == 1 && c.g > c.r && c.g > c.b;
  bool red(Color c) => c.a == 1 && c.r > c.g && c.r > c.b;

  testWidgets('cover edge and the pages below show around a whole sheet', (tester) async {
    onePixelPerPoint(tester);
    await tester.pumpWidget(book(const Color(0xFF1F4D36)));
    expectBook(await picture(tester), cover: green);
    await load(tester);
    expectBook(await picture(tester), cover: green);
  });

  testWidgets('the picture of the cover follows its colour', (tester) async {
    onePixelPerPoint(tester);
    await tester.pumpWidget(book(const Color(0xFF1F4D36)));
    await load(tester);
    await tester.pumpWidget(book(const Color(0xFF8F2A30)));
    expectBook(await picture(tester), cover: red);
  });
}
