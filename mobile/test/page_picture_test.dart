// A page that is one picture: same fields and rules as the web (tests/page-picture.test.ts).
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pin_paper/core/l10n.dart';
import 'package:pin_paper/core/theme/app_theme.dart';
import 'package:pin_paper/data/journal_page.dart';
import 'package:pin_paper/data/page_picture.dart';
import 'package:pin_paper/features/journal/page_picture_view.dart';
import 'package:pin_paper/features/journal/paper_page.dart';

import 'photo_display_test.dart' show png;

class _Host implements PageHost {
  _Host(this.bytes);
  final Uint8List bytes;
  int pictureTaps = 0;
  @override
  Future<Uint8List?> photoBytes(Map<String, dynamic> photo) async => bytes;
  @override
  void transformObject(String list, Object id, double x, double y, double turnDegrees, double sizeFactor) {}
  @override
  void selectObject(String list, Map<String, dynamic> item) {}
  @override
  void editText() {}
  @override
  void editPicture() => pictureTaps++;
  @override
  void toggleListItem(String list, Object id) {}
  @override
  void editPage(void Function(Map<String, dynamic> data) change) {}
}

Map<String, dynamic> photo(int id) =>
    {'id': id, 'assetId': 'a$id', 'x': 20, 'y': 22, 'rotation': -4, 'framed': true, 'z': id, 'size': 180, 'shape': 'square', 'frameStyle': 'tape'};

void main() {
  JournalPage pageWith(List<Map<String, dynamic>> photos) => JournalPage.first().copyWith((d) => d['photos'] = photos);

  test('a page has one picture; the previous one lies on the page again', () {
    final first = pageWith([photo(1), photo(2)]).copyWith((d) => fillPageWith(d, 1, ink: '#111111'));
    expect(pagePicture(first)!.photo, containsPair('id', 1));
    expect(pagePicture(first)!.ink, '#111111');
    expect(loosePhotos(first).single['id'], 2);
    final second = first.copyWith((d) => fillPageWith(d, 2));
    expect(pagePicture(second)!.photo['id'], 2);
    expect(loosePhotos(second).single, {...photo(1), 'locked': false});
  });

  test('another picture replaces it, keeps the chosen words and never touches the writing', () {
    final before = pageWith([photo(1), photo(2)]).copyWith((d) {
      d['note'] = 'Still here';
      fillPageWith(d, 1);
      editPagePicture(d, {'caption': 'label'});
    });
    final after = before.copyWith((d) => replacePagePicture(d, {'pendingUpload': 'token', 'pendingMime': 'image/webp'}, ink: '#222222'));
    expect(after.photos.map((p) => p['id']), [3, 2]);
    expect(pagePicture(after)!.caption, 'label');
    expect(after.hasPendingPhotos, isTrue);
    expect(after.note, 'Still here');
    final payload = (after.toPayload()['photos'] as List).first as Map;
    expect(payload, containsPair('fullPage', true));
    expect(payload.containsKey('pendingUpload'), isFalse);
    final without = after.copyWith(removePagePicture);
    expect(pagePicture(without), isNull);
    expect(without.photos.single['id'], 2);
    expect(without.note, 'Still here');
  });

  test('the picture follows the finger and stops at its edges', () {
    const page = ui.Size(400, 571), wide = ui.Size(1600, 800);
    final picture = PagePicture(photo(1));
    final moved = movedFocus(picture, page: page, image: wide, delta: const Offset(100, 40));
    expect(moved.x, closeTo(50 - 100 / 742 * 100, .1));
    expect(moved.y, 50);
    expect(movedFocus(picture, page: page, image: wide, delta: const Offset(4000, 0)).x, 0);
    expect(movedFocus(PagePicture({...photo(1), 'zoom': 2}), page: page, image: wide, delta: const Offset(0, 57.1)).y, closeTo(40, .1));
    expect(PagePicture({'zoom': .1, 'focusX': -5, 'focusY': 900}).zoom, 1);
    expect(PagePicture({'focusX': -5}).focusX, 0);
  });

  test('words on the picture can be read', () {
    expect(inkFor(Uint8List.fromList([255, 255, 255, 255])), '#2a211c');
    expect(inkFor(Uint8List.fromList([10, 20, 60, 255])), '#fdf8ee');
    expect(inkFor(Uint8List(0)), '#fdf8ee');
  });

  testWidgets('the picture covers the page and hides the writing until it is removed', (tester) async {
    final bytes = await tester.runAsync(() => png(60, 90));
    final host = _Host(bytes!);
    Future<void> show(JournalPage page) async {
      await tester.runAsync(() async {
        await tester.pumpWidget(L10n(
          language: AppLanguage.en,
          child: MaterialApp(theme: AppTheme.light(), home: Scaffold(body: Center(child: SizedBox(width: 350, child: PaperPage(page: page, index: 0, host: host))))),
        ));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pump();
    }

    final plain = pageWith([photo(1)]).copyWith((d) {
      d['note'] = 'Still here';
      d['title'] = 'Stars';
    });
    final full = plain.copyWith((d) => fillPageWith(d, 1));
    await show(full);
    expect(tester.getSize(find.byType(PagePictureView)), tester.getSize(find.byType(PaperPage)));
    expect(find.text('Still here'), findsNothing);
    expect(find.text('Stars'), findsNothing);
    await tester.tapAt(tester.getCenter(find.byType(PaperPage)));
    expect(host.pictureTaps, 1);

    await show(full.copyWith((d) => editPagePicture(d, {'caption': 'title'})));
    expect(find.text('Stars'), findsOneWidget);
    expect(find.text('Still here'), findsNothing);

    await show(full.copyWith(removePagePicture));
    expect(find.byType(PagePictureView), findsNothing);
    expect(find.text('Still here'), findsOneWidget);
  });
}
