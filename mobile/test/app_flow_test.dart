// Widget tests against the in-memory backend: the library decrypts what the
// web would store, edits autosave through the checked RPC, unknown fields
// survive, and a revision conflict shows the keep-both choice.
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pin_paper/core/l10n.dart';
import 'package:pin_paper/core/theme/app_theme.dart';
import 'package:pin_paper/core/theme/tokens.dart';
import 'package:pin_paper/crypto/journal_crypto.dart';
import 'package:pin_paper/data/journal_page.dart';
import 'package:pin_paper/features/auth/auth_screen.dart';
import 'package:pin_paper/features/drawing/drawing_raster.dart';
import 'package:pin_paper/features/journal/journal_screen.dart';
import 'package:pin_paper/features/journal/page_date_picker.dart';
import 'package:pin_paper/features/journal/paper_page.dart';
import 'package:pin_paper/features/library/library_screen.dart';
import 'package:pin_paper/state/session_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_backend.dart';

const journalId = '33333333-3333-4333-8333-333333333333';

Widget host(SessionController? session, Widget child, {AppLanguage language = AppLanguage.en}) {
  final app = L10n(language: language, child: MaterialApp(theme: AppTheme.light(), home: child));
  return session == null ? app : SessionScope(controller: session, child: app);
}

/// Fires the one-second autosave timer, then lets the real encryption and
/// HTTP work finish.
Future<void> settleSave(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 1100));
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pump();
  }
}

/// Opens the full page settings sheet from the writing panel.
Future<void> openPageSheet(WidgetTester tester) async {
  if (find.byKey(const ValueKey('write-note')).evaluate().isNotEmpty) {
    await tester.tap(find.byKey(const ValueKey('write-note')));
    await tester.pumpAndSettle();
  }
  await tester.tap(find.byKey(const ValueKey('writing-settings')));
  await tester.pumpAndSettle();
}

/// A tall screen so the whole page editor is built (it is a lazy list).
void tallScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 3200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  late FakeBackend backend;
  late JournalKey master;
  late JournalPage page;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    backend = FakeBackend();
    backend.client; // created outside the fake-async zone of each test
    master = generateEncryptionKey();
    page = JournalPage.first().copyWith((d) => d
      ..['title'] = 'Summer by the sea'
      ..['note'] = 'Waves and lemonade.'
      ..['visionBoard'] = {'web-only': true});
    await backend.addJournal(master, const Book(id: journalId, title: 'August', tone: 'rose', label: 'summer', cover: 'journal-3'), [page], revision: 5);
  });

  testWidgets('auth form validates before calling the server', (tester) async {
    await tester.pumpWidget(host(null, const AuthScreen()));
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pump();
    expect(find.text('Enter a valid email address.'), findsOneWidget);
    expect(find.text('Use at least 8 characters.'), findsOneWidget);
  });

  testWidgets('auth form speaks Turkish', (tester) async {
    await tester.pumpWidget(host(null, const AuthScreen(), language: AppLanguage.tr));
    expect(find.text('Giriş yap'), findsWidgets);
    expect(find.text('Kurtarma kodunu kullan'), findsOneWidget);
  });

  testWidgets('library decrypts journals and storage use', (tester) async {
    final session = backend.session(master);
    await tester.runAsync(() async {
      await tester.pumpWidget(host(session, const LibraryScreen()));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pump();
    expect(find.text('August'), findsOneWidget);
    expect(find.text('summer'), findsOneWidget);
    expect(find.text('18.0 MB of 250.0 MB'), findsOneWidget);
    // Keys used by the perf scenarios in perf/mobile/.
    expect(find.byKey(const ValueKey('library-list')), findsOneWidget);
    expect(find.byKey(const ValueKey('journal-card-0')), findsOneWidget);
  });

  testWidgets('the library can switch to the grid and remembers the choice', (tester) async {
    SharedPreferences.setMockInitialValues({'scraply-library-view:v1': 'grid'});
    final session = backend.session(master);
    await tester.runAsync(() async {
      await tester.pumpWidget(host(session, const LibraryScreen()));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pump();
    expect(find.byKey(const ValueKey('journal-card-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('shelf')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('view-toggle')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pump();
    expect(find.byKey(const ValueKey('shelf')), findsOneWidget);
    expect((await SharedPreferences.getInstance()).getString('scraply-library-view:v1'), 'shelf');
  });

  testWidgets('the shelf swipes sideways to a new-journal slot and opens a journal on tap', (tester) async {
    final session = backend.session(master);
    await tester.runAsync(() async {
      await tester.pumpWidget(host(session, const LibraryScreen()));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pump();
    expect(find.byKey(const ValueKey('shelf-new')), findsOneWidget);
    expect(find.text('August'), findsWidgets);
    await tester.drag(find.byKey(const ValueKey('shelf')), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(find.text('New journal'), findsWidgets);
    await tester.drag(find.byKey(const ValueKey('shelf')), const Offset(300, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('journal-card-0')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pumpAndSettle();
    expect(find.byType(JournalScreen), findsOneWidget);
  });

  testWidgets('under the shelf: only generic actions, nothing from the journal', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final session = backend.session(master);
    await tester.runAsync(() async {
      await tester.pumpWidget(host(session, const LibraryScreen(), language: AppLanguage.tr));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();
    expect(find.text('Yazmaya devam et'), findsOneWidget);
    expect(find.text('Hayal panosu'), findsOneWidget);
    expect(find.text('Çıkartma'), findsNothing);
    // No page content, title or date leaks onto the library.
    expect(find.text('Waves and lemonade.'), findsNothing);
    expect(find.text('Son yazdığın'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('deck-continue')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();
    expect(find.byType(JournalScreen), findsOneWidget);
    // "Continue writing" opens straight on the writing sheet of that page.
    expect(find.byKey(const ValueKey('page-writing')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('writing-done')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('journal-page')), findsOneWidget);
  });

  testWidgets('on the new-journal slot the deck steps aside', (tester) async {
    final session = backend.session(master);
    await tester.runAsync(() async {
      await tester.pumpWidget(host(session, const LibraryScreen()));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();
    await tester.drag(find.byKey(const ValueKey('shelf')), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('deck-continue')), findsNothing);
  });

  testWidgets('an edit autosaves with the expected revision and keeps unknown fields', (tester) async {
    final session = backend.session(master);
    const book = Book(id: journalId, title: 'August', tone: 'rose', label: 'summer');
    await tester.runAsync(() async {
      await tester.pumpWidget(host(session, const JournalScreen(book: book)));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();
    expect(find.text('Summer by the sea'), findsOneWidget);
    expect(find.text('Saved'), findsOneWidget);
    expect(find.byKey(const ValueKey('journal-page')), findsOneWidget);
    expect(find.byKey(const ValueKey('add-sticker')), findsOneWidget);

    await tester.tap(find.text('slow mornings'));
    await settleSave(tester);
    expect(backend.revisions[journalId], 6);
    final key = await session.journals.journalKey(master, journalId);
    final saved = await tester.runAsync(() => decryptJson(
        Map<String, dynamic>.from(backend.pages[journalId]!.single['encrypted_payload'] as Map), key));
    expect((saved['joys'] as List).first['done'], isTrue);
    expect(saved['visionBoard'], {'web-only': true});
    expect(find.text('Saved'), findsOneWidget);
  });

  testWidgets('a conflict keeps the draft and offers both choices', (tester) async {
    final session = backend.session(master);
    const book = Book(id: journalId, title: 'August', tone: 'rose', label: 'summer');
    await tester.runAsync(() async {
      await tester.pumpWidget(host(session, const JournalScreen(book: book)));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();
    backend.revisions[journalId] = 9; // another device saved meanwhile

    await tester.tap(find.text('good music'));
    await settleSave(tester);
    expect(find.text('Save draft as a separate journal'), findsOneWidget);
    expect(find.text('Discard my draft and open cloud version'), findsOneWidget);
    expect(backend.revisions[journalId], 9, reason: 'the newer cloud version must not be overwritten');
    final draft = await tester.runAsync(() => session.local.readDraft(testUserId, journalId, master));
    expect(draft!.pendingSync, isTrue);
    expect((draft.pages.single.joys[1])['done'], isTrue);
  });

  testWidgets('drawing mode saves a drawing the web can read next to unknown fields', (tester) async {
    final session = backend.session(master);
    const book = Book(id: journalId, title: 'August', tone: 'rose', label: 'summer');
    await tester.runAsync(() async {
      await tester.pumpWidget(host(session, const JournalScreen(book: book)));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('start-drawing')));
    await tester.pump();
    expect(find.byKey(const ValueKey('drawing-surface')), findsOneWidget);
    expect(find.byKey(const ValueKey('add-sticker')), findsNothing);

    final surface = tester.getTopLeft(find.byKey(const ValueKey('drawing-surface')));
    final gesture = await tester.startGesture(surface + const Offset(60, 120));
    await gesture.moveBy(const Offset(120, 10));
    await gesture.moveBy(const Offset(60, 40));
    await gesture.up();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 600)));
    await tester.pump();
    await settleSave(tester);

    final key = await session.journals.journalKey(master, journalId);
    final saved = await tester.runAsync(() => decryptJson(
        Map<String, dynamic>.from(backend.pages[journalId]!.single['encrypted_payload'] as Map), key));
    expect(saved['drawingData'], startsWith('data:image/png;base64,'));
    expect(isValidInlineDrawing(saved['drawingData'] as String), isTrue);
    expect(saved['visionBoard'], {'web-only': true});

    await tester.tap(find.byKey(const ValueKey('drawing-done')));
    await tester.pump();
    expect(find.byKey(const ValueKey('drawing-surface')), findsNothing);
    expect(find.byKey(const ValueKey('add-sticker')), findsOneWidget);
  });

  Future<Map<String, dynamic>> openAndSwitch(WidgetTester tester, SessionController session, String template) async {
    tallScreen(tester);
    const book = Book(id: journalId, title: 'August', tone: 'rose', label: 'summer');
    await tester.runAsync(() async {
      await tester.pumpWidget(host(session, const JournalScreen(book: book)));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('add-area')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('template-$template')));
    await tester.pumpAndSettle();
    return {};
  }

  Future<Map<String, dynamic>> savedPage(WidgetTester tester, SessionController session) async {
    await settleSave(tester);
    await settleSave(tester);
    final key = await session.journals.journalKey(master, journalId);
    return (await tester.runAsync(() => decryptJson(
        Map<String, dynamic>.from(backend.pages[journalId]!.single['encrypted_payload'] as Map), key)))!;
  }

  testWidgets('habit tracker, mood and weekly plan are edited on the phone', (tester) async {
    final session = backend.session(master);
    await openAndSwitch(tester, session, 'habit');
    expect(find.text('This page uses a layout that is edited on the web for now.'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('habit-2')));
    await tester.pump();
    var saved = await savedPage(tester, session);
    expect(saved['template'], 'habit');
    expect((saved['trackerChecks'] as List)[2], isTrue);
    expect(saved['visionBoard'], {'web-only': true});

    await tester.tap(find.byKey(const ValueKey('add-area')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('template-mood')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('mood-marker-1')));
    await tester.tap(find.byKey(const ValueKey('mood-day-4')));
    await tester.pump();
    saved = await savedPage(tester, session);
    expect((saved['moodEntries'] as List)[4], {'marker': '😌', 'color': '#9fc7ad'});
    expect((saved['moodEntries'] as List).take(4), everyElement(isNull));

    await tester.tap(find.byKey(const ValueKey('add-area')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('template-weekly')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('weekly-1')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('weekly-note')), 'Dentist at 10');
    await tester.pump();
    saved = await savedPage(tester, session);
    expect((saved['weeklyNotes'] as List)[1], 'Dentist at 10');
  });

  testWidgets('the Vision board button opens one standalone board that is not on the shelf', (tester) async {
    await tester.runAsync(() => backend.addJournal(
          master,
          const Book(id: '22222222-2222-4222-8222-222222222222', title: 'Vision board', tone: 'sage', label: '', extra: {'kind': 'board'}),
          [],
          revision: 1,
        ));
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final session = backend.session(master);
    await tester.runAsync(() async {
      await tester.pumpWidget(host(session, const LibraryScreen()));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();
    expect(find.text('August'), findsOneWidget);
    expect(find.byKey(const ValueKey('journal-card-1')), findsNothing, reason: 'the board is not a shelf journal');

    await tester.tap(find.byKey(const ValueKey('deck-vision')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(JournalScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('vision-add')), findsOneWidget);
    expect(find.byTooltip('Add page'), findsNothing);
  });

  testWidgets('dragging an object with one finger moves it, also after press and hold', (tester) async {
    final session = backend.session(master);
    const book = Book(id: journalId, title: 'August', tone: 'rose', label: 'summer');
    await tester.runAsync(() async {
      await tester.pumpWidget(host(session, const JournalScreen(book: book)));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('add-free-text')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('free-text-field')), 'Drag me');
    await tester.tap(find.text('Done').last);
    await tester.pumpAndSettle();
    var saved = await savedPage(tester, session);
    final before = Map<String, dynamic>.from((saved['freeTexts'] as List).single as Map);

    // A quick swipe over an object that is not held does not move it (it turns the page).
    final at = tester.getCenter(find.text('Drag me'));
    final quick = await tester.startGesture(at);
    for (var i = 0; i < 6; i++) {
      await quick.moveBy(const Offset(0, 20));
    }
    await quick.up();
    await tester.pumpAndSettle();
    saved = await savedPage(tester, session);
    expect((saved['freeTexts'] as List).single['y'], before['y'], reason: 'not held: stays put');

    final hold = await tester.startGesture(tester.getCenter(find.text('Drag me')));
    await tester.pump(const Duration(milliseconds: 700));
    await hold.moveBy(const Offset(0, 80));
    await tester.pump();
    await hold.up();
    await tester.pumpAndSettle();
    saved = await savedPage(tester, session);
    expect(((saved['freeTexts'] as List).single['y'] as num) > (before['y'] as num), isTrue);
    // Held after the press: the page may not turn, and Done lets go.
    expect(find.byKey(const ValueKey('hold-bar')), findsOneWidget);
    before['y'] = (saved['freeTexts'] as List).single['y'];
    final held = await tester.startGesture(tester.getCenter(find.text('Drag me')));
    for (var i = 0; i < 6; i++) {
      await held.moveBy(const Offset(0, 20));
    }
    await held.up();
    await tester.pumpAndSettle();
    saved = await savedPage(tester, session);
    expect(((saved['freeTexts'] as List).single['y'] as num) > (before['y'] as num), isTrue, reason: 'held: a direct drag moves it');
    await tester.tap(find.descendant(of: find.byKey(const ValueKey('hold-bar')), matching: find.byType(FilledButton)));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('hold-bar')), findsNothing);
  });

  testWidgets('vision board: add, edit and finish a goal', (tester) async {
    final session = backend.session(master);
    await openAndSwitch(tester, session, 'vision');
    await tester.tap(find.byKey(const ValueKey('vision-add')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('vision-area-travel')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('vision-goal-text')), 'See the northern lights');
    await tester.pump();
    await tester.tap(find.byType(Switch));
    await tester.pump();
    final saved = await savedPage(tester, session);
    expect(saved['template'], 'vision');
    expect(saved['pattern'], 'cork');
    final goals = saved['visionGoals'] as List;
    expect(goals.single['category'], 'travel');
    expect(goals.single['text'], 'See the northern lights');
    expect(goals.single['done'], isTrue);
  });

  testWidgets('writing style: font and size are saved with the web names', (tester) async {
    tallScreen(tester);
    final session = backend.session(master);
    const book = Book(id: journalId, title: 'August', tone: 'rose', label: 'summer');
    await tester.runAsync(() async {
      await tester.pumpWidget(host(session, const JournalScreen(book: book)));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();
    await openPageSheet(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('font-ink')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('font-mono')));
    await tester.pumpAndSettle();
    await tester.drag(find.byKey(const ValueKey('font-size')), const Offset(300, 0));
    await tester.pumpAndSettle();
    final saved = await savedPage(tester, session);
    expect(saved['font'], 'mono');
    expect(saved['fontSize'], 34);
    expect(saved['visionBoard'], {'web-only': true});
  });

  testWidgets('pages can be moved and reordered; order is saved with the same page ids', (tester) async {
    tallScreen(tester);
    final session = backend.session(master);
    const otherId = '55555555-5555-4555-8555-555555555555';
    const book = Book(id: otherId, title: 'Trip', tone: 'sage', label: '');
    final ids = [
      'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
      'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
      'cccccccc-cccc-4ccc-8ccc-cccccccccccc',
    ];
    final pages = [
      for (var i = 0; i < 3; i++) JournalPage(id: ids[i], data: {'title': 'Day ${i + 1}', 'visionBoard': 'web-only'}),
    ];
    await tester.runAsync(() => backend.addJournal(master, book, pages));
    await tester.runAsync(() async {
      await tester.pumpWidget(host(session, const JournalScreen(book: book)));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();

    Future<List<(String, Object?)>> saved() async {
      await settleSave(tester);
      await settleSave(tester);
      final key = await session.journals.journalKey(master, otherId);
      final rows = [...backend.pages[otherId]!]..sort((a, b) => (a['position'] as int).compareTo(b['position'] as int));
      return (await tester.runAsync(() async => [
            for (final row in rows)
              (row['id'] as String, (await decryptJson(Map<String, dynamic>.from(row['encrypted_payload'] as Map), key))['title'])
          ]))!;
    }

    // Menu: move the first page later.
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Move later'));
    await tester.pumpAndSettle();
    expect(find.text('Page 2 / 3'), findsOneWidget, reason: 'stays on the moved page');
    expect(await saved(), [(ids[1], 'Day 2'), (ids[0], 'Day 1'), (ids[2], 'Day 3')]);

    // Sheet: move the last page to the top with the arrows.
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Page order'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('order-up-2')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('order-up-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done').last);
    await tester.pumpAndSettle();
    expect(await saved(), [(ids[2], 'Day 3'), (ids[1], 'Day 2'), (ids[0], 'Day 1')]);
    expect(find.text('Page 3 / 3'), findsOneWidget, reason: 'the page that was open stays open');
  });

  testWidgets('free text: add, edit, resize and remove', (tester) async {
    final session = backend.session(master);
    const book = Book(id: journalId, title: 'August', tone: 'rose', label: 'summer');
    await tester.runAsync(() async {
      await tester.pumpWidget(host(session, const JournalScreen(book: book)));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('add-free-text')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('free-text-field')), 'Write anywhere');
    await tester.tap(find.text('Done').last);
    await tester.pumpAndSettle();
    var saved = await savedPage(tester, session);
    var texts = saved['freeTexts'] as List;
    expect(texts.single['text'], 'Write anywhere');
    expect(texts.single['size'], 18);
    expect(saved['visionBoard'], {'web-only': true});

    await tester.tap(find.text('Write anywhere'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10)); // the sheet stays open; close it
    await tester.pumpAndSettle();
    await tester.tap(find.text('Write anywhere'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('edit-free-text')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('free-text-field')), 'Changed');
    await tester.tap(find.text('Done').last);
    await tester.pumpAndSettle();
    saved = await savedPage(tester, session);
    texts = saved['freeTexts'] as List;
    expect(texts.single['text'], 'Changed');
    expect(texts.single['size'], 21);

    await tester.tap(find.text('Changed'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove text'));
    await tester.pumpAndSettle();
    saved = await savedPage(tester, session);
    expect(saved['freeTexts'], isEmpty);
  });

  testWidgets('writing fills the screen in the page\'s paper and shows the typed text', (tester) async {
    final session = backend.session(master);
    const book = Book(id: journalId, title: 'August', tone: 'rose', label: 'summer');
    await tester.runAsync(() async {
      await tester.pumpWidget(host(session, const JournalScreen(book: book)));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('write-note')));
    await tester.pumpAndSettle();
    // The writing sheet takes the place of the page, with the title and the text on it.
    // Only the faded placed items remain of the page behind the sheet; the page itself is not shown.
    expect(find.byKey(const ValueKey('journal-page')), findsNothing);
    final sheet = find.byKey(const ValueKey('writing-sheet'));
    expect(sheet, findsOneWidget);
    expect(find.descendant(of: sheet, matching: find.text('Summer by the sea')), findsOneWidget);
    expect(find.text('Waves and lemonade.'), findsOneWidget);
    expect(find.text('19 characters'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('page-writing')), 'Salt on my lips');
    await tester.pump();
    expect(find.text('15 characters'), findsOneWidget);
    final saved = await savedPage(tester, session);
    expect(saved['note'], 'Salt on my lips');

    await tester.tap(find.byKey(const ValueKey('writing-done')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('page-writing')), findsNothing);
    // The page shows what was written; tapping it starts writing again.
    await tester.tap(find.descendant(of: find.byType(PaperPage), matching: find.text('Salt on my lips')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('page-writing')), findsOneWidget);
  });

  testWidgets('back while writing closes the writing sheet, not the journal', (tester) async {
    final session = backend.session(master);
    const book = Book(id: journalId, title: 'August', tone: 'rose', label: 'summer');
    await tester.runAsync(() async {
      await tester.pumpWidget(host(session, const JournalScreen(book: book)));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('write-note')));
    await tester.pumpAndSettle();
    final handled = await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(handled, isTrue);
    expect(find.byKey(const ValueKey('page-writing')), findsNothing);
    expect(find.byType(JournalScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('journal-page')), findsOneWidget);
  });

  testWidgets('the slim writing bar changes font, size and ink without leaving the text', (tester) async {
    final session = backend.session(master);
    const book = Book(id: journalId, title: 'August', tone: 'rose', label: 'summer');
    await tester.runAsync(() async {
      await tester.pumpWidget(host(session, const JournalScreen(book: book)));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('write-note')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('writing-settings')), findsOneWidget);
    // Font choices stay folded away until asked for.
    expect(find.byKey(const ValueKey('quick-font-serif')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('writing-fonts')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('quick-font-serif')));
    await tester.tap(find.byKey(const ValueKey('quick-size-up')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('writing-inks')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('quick-font-serif')), findsNothing);
    final inkKey = colorToHex(PaperColors.inks.last);
    await tester.tap(find.byKey(ValueKey('quick-ink-$inkKey')));
    await tester.pump();
    final saved = await savedPage(tester, session);
    expect(saved['font'], 'serif');
    expect(saved['fontSize'], isA<int>());
    expect(saved['textColor'], inkKey);
    expect(find.byKey(const ValueKey('page-writing')), findsOneWidget);
    // The text on the sheet uses the new font and ink.
    final field = tester.widget<TextField>(find.byKey(const ValueKey('page-writing')));
    expect(field.style?.color, PaperColors.inks.last);
  });

  testWidgets('rotation: type exact degrees, straighten, and twist with two fingers', (tester) async {
    final session = backend.session(master);
    const book = Book(id: journalId, title: 'August', tone: 'rose', label: 'summer');
    await tester.runAsync(() async {
      await tester.pumpWidget(host(session, const JournalScreen(book: book)));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('add-free-text')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('free-text-field')), 'Turn me');
    await tester.tap(find.text('Done').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Turn me'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('rotation-degrees')), '45');
    await tester.pumpAndSettle();
    var saved = await savedPage(tester, session);
    expect((saved['freeTexts'] as List).single['rotation'], 45);

    await tester.enterText(find.byKey(const ValueKey('rotation-degrees')), '-200'); // wraps to 160
    await tester.pumpAndSettle();
    saved = await savedPage(tester, session);
    expect((saved['freeTexts'] as List).single['rotation'], 160);

    await tester.tap(find.byKey(const ValueKey('rotation-reset')));
    await tester.pumpAndSettle();
    saved = await savedPage(tester, session);
    expect((saved['freeTexts'] as List).single['rotation'], 0);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    // Pick the text up with a press, then two fingers twist it a quarter turn clockwise.
    final center = tester.getCenter(find.text('Turn me')) + const Offset(0, 0);
    final press = await tester.startGesture(center);
    await tester.pump(const Duration(milliseconds: 700));
    await press.up();
    await tester.pumpAndSettle();
    // Both fingers stay left of the corner handle, twisting around their middle.
    final now = tester.getCenter(find.text('Turn me'));
    final mid = now + const Offset(-18, 0);
    final a = await tester.startGesture(mid + const Offset(-9, 0), pointer: 1);
    final b = await tester.startGesture(mid + const Offset(9, 0), pointer: 2);
    await tester.pump();
    for (var i = 1; i <= 9; i++) {
      // Twisting a little while spreading, so the pinch is recognised as one.
      final angle = i * 10 * 3.14159265 / 180, reach = 9.0 + i * 2;
      await a.moveTo(mid + Offset(-reach * math.cos(angle), -reach * math.sin(angle)));
      await b.moveTo(mid + Offset(reach * math.cos(angle), reach * math.sin(angle)));
      await tester.pump();
    }
    await a.up();
    await b.up();
    await tester.pumpAndSettle();
    saved = await savedPage(tester, session);
    expect(((saved['freeTexts'] as List).single['rotation'] as num).toDouble(), inInclusiveRange(20, 100));
  });

  testWidgets('library offers to retry a failed cleanup and then frees the files', (tester) async {
    backend.pendingDeletions.add({'id': 'job-1', 'storage_paths': ['u/j/a.bin', 'u/j/b.bin']});
    final session = backend.session(master);
    await tester.runAsync(() async {
      await tester.pumpWidget(host(session, const LibraryScreen()));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();
    expect(find.byKey(const ValueKey('pending-cleanup')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('retry-cleanup')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump();
    expect(backend.removedStoragePaths, ['u/j/a.bin', 'u/j/b.bin']);
    expect(backend.pendingDeletions, isEmpty);
    expect(find.byKey(const ValueKey('pending-cleanup')), findsNothing);
  });

  testWidgets('reading mode hides the tools; a page can be shared as a PNG image', (tester) async {
    final session = backend.session(master);
    const book = Book(id: journalId, title: 'August', tone: 'rose', label: 'summer');
    await tester.runAsync(() async {
      await tester.pumpWidget(host(session, const JournalScreen(book: book)));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();
    final shared = <String>[];
    final original = sharePageImage;
    addTearDown(() => sharePageImage = original);
    sharePageImage = (png, name, text) async {
      expect(png.sublist(1, 4), [0x50, 0x4E, 0x47], reason: 'PNG signature');
      expect(png.length, greaterThan(1000));
      shared.add(name);
    };

    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reading mode'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('add-sticker')), findsNothing);
    expect(find.byKey(const ValueKey('exit-reading')), findsOneWidget);
    await tester.tap(find.text('slow mornings'));
    await tester.pump();
    expect(backend.revisions[journalId], 5, reason: 'nothing can be edited while reading');

    await tester.tap(find.byIcon(Icons.ios_share));
    // Drawing and compressing the textured page takes real time.
    for (var i = 0; i < 50 && shared.isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await tester.pump();
    }
    expect(shared, ['Today.png']);

    await tester.tap(find.byKey(const ValueKey('exit-reading')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('add-sticker')), findsOneWidget);
  });

  testWidgets('template lock is saved and freezes the position sliders', (tester) async {
    final session = backend.session(master);
    await openAndSwitch(tester, session, 'habit');
    await openPageSheet(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('template-lock')));
    await tester.pumpAndSettle();
    expect(tester.widgetList<Slider>(find.byType(Slider)).where((s) => s.onChanged == null).length, 4, reason: 'only the four position sliders freeze, font size stays free');
    await tester.tap(find.text('Done').last);
    await tester.pumpAndSettle();
    final saved = await savedPage(tester, session);
    expect(saved['templateLocked'], isTrue);
    expect(saved['visionBoard'], {'web-only': true});
  });

  testWidgets('on a phone the page editor opens low and the page stays in view as a live preview', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400); // 360 x 800
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final session = backend.session(master);
    const book = Book(id: journalId, title: 'August', tone: 'rose', label: 'summer');
    await tester.runAsync(() async {
      await tester.pumpWidget(host(session, const JournalScreen(book: book)));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();
    await tester.tap(find.byTooltip('Show menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit page'));
    await tester.pumpAndSettle();
    final editor = tester.getRect(find.byKey(const ValueKey('page-edit-sheet')));
    // The editor takes under half the screen ...
    expect(editor.height, lessThan(800 * .5));
    // ... and the whole page fits above it.
    final page = tester.getRect(find.byKey(const ValueKey('journal-page')));
    expect(page.bottom, lessThanOrEqualTo(editor.top + 1));
    expect(page.height, greaterThan(150));
    // A change in the editor shows on the page right away.
    await tester.tap(find.byKey(const ValueKey('font-ink')));
    await tester.pumpAndSettle();
    expect(tester.widget<PaperPage>(find.byKey(const ValueKey('journal-page'))).page.font, 'ink');
    // Pulled up for the longer settings, a strip of the page still shows; when the editor closes the page is full size.
    await tester.drag(find.byKey(const ValueKey('page-edit-handle')), const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byKey(const ValueKey('journal-page'))).height, greaterThan(0));
    await tester.tap(find.text('Done').last);
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byKey(const ValueKey('journal-page'))).height, greaterThan(page.height));
    expect(tester.takeException(), isNull);
  });

  testWidgets('page settings opened while writing keep the writing sheet in view above the editor', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400); // 360 x 800
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final session = backend.session(master);
    const book = Book(id: journalId, title: 'August', tone: 'rose', label: 'summer');
    await tester.runAsync(() async {
      await tester.pumpWidget(host(session, const JournalScreen(book: book)));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();
    await openPageSheet(tester);
    final editor = tester.getRect(find.byKey(const ValueKey('page-edit-sheet')));
    final sheet = tester.getRect(find.byKey(const ValueKey('writing-sheet')));
    expect(sheet.bottom, lessThanOrEqualTo(editor.top + 1));
    expect(sheet.height, greaterThan(150));
    expect(tester.takeException(), isNull);
  });

  testWidgets('on a phone with the keyboard open the written text keeps most of the screen', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400); // 360 x 800
    tester.view.devicePixelRatio = 3;
    tester.view.viewInsets = const FakeViewPadding(bottom: 300 * 3); // keyboard
    addTearDown(tester.view.reset);
    final session = backend.session(master);
    const book = Book(id: journalId, title: 'August', tone: 'rose', label: 'summer');
    await tester.runAsync(() async {
      await tester.pumpWidget(host(session, const JournalScreen(book: book)));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('write-note')));
    await tester.pumpAndSettle();
    final sheet = tester.getRect(find.byKey(const ValueKey('writing-sheet')));
    final bar = tester.getRect(find.byKey(const ValueKey('writing-toolbar')));
    final field = tester.getRect(find.byKey(const ValueKey('page-writing')));
    expect(field.width, greaterThan(360 * .8));
    // The style options are one slim bar, not a panel over half the screen.
    expect(bar.height, lessThan(64));
    expect(bar.top, greaterThanOrEqualTo(sheet.bottom));
    expect(bar.bottom, lessThanOrEqualTo(800 - 300 + 1));
    expect(sheet.height, greaterThan((800 - 300) * .6));
    // Done sits in the top bar.
    expect(tester.getRect(find.byKey(const ValueKey('writing-done'))).bottom, lessThanOrEqualTo(sheet.top));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the writing panel moves the page to an earlier day, saved like any page date', (tester) async {
    final session = backend.session(master);
    const book = Book(id: journalId, title: 'August', tone: 'rose', label: 'summer');
    await tester.runAsync(() async {
      await tester.pumpWidget(host(session, const JournalScreen(book: book)));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('write-note')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('writing-date')));
    await tester.pumpAndSettle();
    expect(find.byType(PageDateDialog), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('page-date-yesterday')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('page-date-confirm')));
    await tester.pumpAndSettle();

    final now = DateTime.now();
    final yesterday = isoDate(DateTime(now.year, now.month, now.day - 1));
    final saved = await savedPage(tester, session);
    expect(saved['pageDate'], yesterday);
    expect(saved['note'], 'Waves and lemonade.');
    expect(saved['visionBoard'], {'web-only': true});
    // Still writing on the same page, and the sheet shows the new day.
    expect(find.byKey(const ValueKey('page-writing')), findsOneWidget);
    final shown = tester.widget<Text>(find.descendant(
      of: find.byKey(const ValueKey('writing-sheet-date')),
      matching: find.byType(Text),
    ));
    expect(shown.data, isNot(contains('No date')));
    await tester.tap(find.byKey(const ValueKey('writing-done')));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byType(PaperPage), matching: find.text(yesterday)), findsOneWidget);
  });

  testWidgets('pages turn only when dragged from the page edge, not from the middle', (tester) async {
    final session = backend.session(master);
    const book = Book(id: journalId, title: 'August', tone: 'rose', label: 'summer');
    await tester.runAsync(() async {
      await tester.pumpWidget(host(session, const JournalScreen(book: book)));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('add-past-page')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('page-date-confirm')));
    await tester.pumpAndSettle();
    expect(find.text('Page 2 / 2'), findsOneWidget);

    // A swipe from the middle of the page does nothing.
    final middle = tester.getCenter(find.byKey(const ValueKey('journal-page')));
    await tester.dragFrom(middle, const Offset(300, 0));
    await tester.pumpAndSettle();
    expect(find.text('Page 2 / 2'), findsOneWidget);

    // Dragging in from the left edge goes back a page, and from the right edge forward again.
    final size = tester.view.physicalSize / tester.view.devicePixelRatio;
    await tester.dragFrom(Offset(20, size.height / 2), const Offset(300, 0));
    await tester.pumpAndSettle();
    expect(find.text('Page 1 / 2'), findsOneWidget);
    await tester.dragFrom(Offset(size.width - 20, size.height / 2), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(find.text('Page 2 / 2'), findsOneWidget);
  });

  testWidgets('a page can be added for an earlier day from the menu', (tester) async {
    final session = backend.session(master);
    const book = Book(id: journalId, title: 'August', tone: 'rose', label: 'summer');
    await tester.runAsync(() async {
      await tester.pumpWidget(host(session, const JournalScreen(book: book)));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('add-past-page')));
    await tester.pumpAndSettle();
    // The calendar opens on yesterday; go back one month and pick the 3rd.
    await tester.tap(find.byKey(const ValueKey('page-date-previous')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('page-date-day-3')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('page-date-confirm')));
    await tester.pumpAndSettle();
    expect(find.text('Page 2 / 2'), findsOneWidget);

    final now = DateTime.now();
    final yesterday = DateTime(now.year, now.month, now.day - 1);
    final expected = isoDate(DateTime(yesterday.year, yesterday.month - 1, 3));
    await settleSave(tester);
    await settleSave(tester);
    final key = await session.journals.journalKey(master, journalId);
    final rows = [...backend.pages[journalId]!]..sort((a, b) => (a['position'] as int).compareTo(b['position'] as int));
    final dates = (await tester.runAsync(() async => [
          for (final row in rows) (await decryptJson(Map<String, dynamic>.from(row['encrypted_payload'] as Map), key))['pageDate'],
        ]))!;
    expect(dates, [todayIso(), expected]);
  });

  testWidgets('the date picker speaks Turkish and stops one year ahead', (tester) async {
    await tester.pumpWidget(host(
      null,
      Scaffold(body: PageDateDialog(initial: '2028-06-01', today: DateTime(2026, 12, 15))),
      language: AppLanguage.tr,
    ));
    await tester.pump();
    // Later than one year ahead is pulled back to the last allowed day.
    expect(find.byKey(const ValueKey('page-date-selected')), findsOneWidget);
    expect(find.text('15 Ara 2027'), findsOneWidget);
    expect(find.text('Aralık'), findsWidgets);
    expect(find.text('Tarih seç'), findsOneWidget);
    final next = tester.widget<IconButton>(find.byKey(const ValueKey('page-date-next')));
    expect(next.onPressed, isNull);
    // Days after the last allowed one cannot be picked.
    await tester.tap(find.byKey(const ValueKey('page-date-day-20')));
    await tester.pump();
    expect(find.text('15 Ara 2027'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('page-date-day-2')));
    await tester.pump();
    expect(find.text('2 Ara 2027'), findsOneWidget);
  });
}
