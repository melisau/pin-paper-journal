import 'package:flutter_test/flutter_test.dart';
import 'package:pin_paper/core/theme/ink_fonts.dart';
import 'package:pin_paper/data/journal_page.dart';

void main() {
  test('unknown fields round-trip and device-only fields are dropped', () {
    final page = JournalPage(id: '0f8fad5b-d9cb-469f-a165-70867728950e', data: {
      'title': 'Hello',
      'template': 'vision',
      'visionBoard': {'tiles': [1, 2, 3]},
      'photos': [
        {'id': 1, 'assetId': 'a', 'x': 1, 'y': 2, 'src': 'blob:x', 'loadError': 'nope'},
        {'id': 2, 'pendingUpload': 'tok', 'pendingMime': 'image/webp', 'x': 3, 'y': 4},
      ],
      'drawingData': '',
    });
    final edited = page.copyWith((d) => d['note'] = 'changed');
    final payload = edited.toPayload();
    expect(payload['visionBoard'], {'tiles': [1, 2, 3]});
    expect(payload['template'], 'vision');
    expect(payload['note'], 'changed');
    expect(payload.containsKey('drawingData'), isFalse);
    expect(payload['photos'], [
      {'id': 1, 'assetId': 'a', 'x': 1, 'y': 2},
      {'id': 2, 'x': 3, 'y': 4},
    ]);
    // The original is untouched (copy on write).
    expect(page.data['note'], isNull);
  });

  test('defaults match the web when fields are missing', () {
    final page = JournalPage(id: 'x', data: {});
    expect(page.title, 'Today, I want to remember…');
    expect(page.pageName(2), 'Page 3');
    expect(page.pattern, 'lined');
    expect(page.paperColor, '#fffdf7');
    expect(page.textColor, '#66564b');
    expect(page.fontSize, 18);
    expect(page.joysVisible, isTrue);
    expect(page.joyPosition, (x: 53.0, y: 61.0));
    expect(page.templateTitle, '');
    expect(JournalPage(id: 'x', data: {'template': 'todo'}).templateTitle, 'To-do list');
  });

  test('blank pages get a UUID v4 and keep the paper style', () {
    final first = JournalPage.first();
    final styled = first.copyWith((d) => d..['paperColor'] = '#e8dfd0'..['pattern'] = 'grid');
    final next = JournalPage.blank(2, styleFrom: styled);
    expect(next.hasValidId, isTrue);
    expect(next.pageName(1), 'Page 2');
    expect(next.paperColor, '#e8dfd0');
    expect(next.pattern, 'grid');
    expect(first.joys.length, 3);
  });

  test('nextId and nextZ', () {
    expect(JournalPage.nextId([]), 1);
    expect(JournalPage.nextId([{'id': 4}, {'id': 2}]), 5);
    final page = JournalPage(id: 'x', data: {
      'photos': [{'z': 3}],
      'placed': [{'z': 7}],
    });
    expect(JournalPage.nextZ(page), 8);
  });

  test('book metadata keeps unknown fields and ignores unknown covers', () {
    final book = Book.fromMetadata('id', {'title': 'T', 'tone': 'sage', 'label': 'L', 'cover': 'nope', 'theme': 'Blush'});
    expect(book.cover, isNull);
    expect(book.copyWith(title: 'U').toMetadata(), {'theme': 'Blush', 'title': 'U', 'tone': 'sage', 'label': 'L'});
  });

  test('every web font name maps to a bundled family; unknown names fall back to handwriting', () {
    expect({for (final f in pageFonts) f: inkFamily(f)}, {
      'hand': 'ScraplyHand', 'ink': 'ScraplyInk', 'serif': 'ScraplySerif', 'sans': 'ScraplySans', 'mono': 'ScraplyMono',
    });
    expect(inkFamily('something-new'), 'ScraplyHand');
  });

  test('page dates are written and read as the shared YYYY-MM-DD day', () {
    expect(isoDate(DateTime(2026, 3, 5)), '2026-03-05');
    expect(isoDate(DateTime(987, 11, 30)), '0987-11-30');
    // An earlier day than the 1st rolls back into the previous month.
    expect(isoDate(DateTime(2026, 1, 0)), '2025-12-31');
    expect(parseIsoDate('2026-03-05'), DateTime(2026, 3, 5));
    expect(parseIsoDate(' 2024-02-29 '), DateTime(2024, 2, 29));
    expect(parseIsoDate('2026-02-30'), isNull);
    expect(parseIsoDate(''), isNull);
    expect(parseIsoDate('5.3.2026'), isNull);
    expect(todayIso(), isoDate(DateTime.now()));
  });
}
