// Widget tests against the in-memory backend: the library decrypts what the
// web would store, edits autosave through the checked RPC, unknown fields
// survive, and a revision conflict shows the keep-both choice.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pin_paper/core/l10n.dart';
import 'package:pin_paper/core/theme/app_theme.dart';
import 'package:pin_paper/crypto/journal_crypto.dart';
import 'package:pin_paper/data/journal_page.dart';
import 'package:pin_paper/features/auth/auth_screen.dart';
import 'package:pin_paper/features/drawing/drawing_raster.dart';
import 'package:pin_paper/features/journal/journal_screen.dart';
import 'package:pin_paper/features/library/library_screen.dart';
import 'package:pin_paper/state/session_controller.dart';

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

void main() {
  late FakeBackend backend;
  late JournalKey master;
  late JournalPage page;

  setUp(() async {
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
}
