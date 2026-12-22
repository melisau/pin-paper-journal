// Renders phone screenshots of the main screens against the in-memory
// backend. Not part of the normal test run:
//   flutter test --update-goldens tool/screens
// Output: tool/screens/out/*.png
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pin_paper/core/l10n.dart';
import 'package:pin_paper/core/theme/app_theme.dart';
import 'package:pin_paper/core/theme/ink_fonts.dart';
import 'package:pin_paper/crypto/journal_crypto.dart';
import 'package:pin_paper/data/journal_page.dart';
import 'package:pin_paper/data/page_templates.dart';
import 'package:pin_paper/features/auth/auth_screen.dart';
import 'package:pin_paper/features/journal/journal_screen.dart';
import 'package:pin_paper/features/journal/paper_page.dart';
import 'package:pin_paper/features/library/library_screen.dart';
import 'package:pin_paper/features/onboarding/onboarding_screen.dart';
import 'package:pin_paper/state/session_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../test/support/fake_backend.dart';

Future<void> loadFont(String family, List<String> paths) async {
  final loader = FontLoader(family);
  for (final path in paths) {
    if (File(path).existsSync()) loader.addFont(Future.value(ByteData.sublistView(File(path).readAsBytesSync())));
  }
  await loader.load();
}

class _PhotoHost implements PageHost {
  _PhotoHost(this.images);
  final Map<String, Uint8List> images;
  @override
  Future<Uint8List?> photoBytes(Map<String, dynamic> photo) async => images[photo['assetId']];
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

Future<Uint8List> samplePhoto(int w, int h, Color a, Color b) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  final rect = Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble());
  canvas.drawRect(rect, ui.Paint()..shader = ui.Gradient.linear(rect.topLeft, rect.bottomRight, [a, b]));
  canvas.drawCircle(rect.center, w < h ? w / 4 : h / 4, ui.Paint()..color = const Color(0x66FFFFFF));
  final image = await recorder.endRecording().toImage(w, h);
  return (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
}

void main() {
  late FakeBackend backend;
  late JournalKey master;

  setUpAll(() async {
    const roboto = '/opt/flutter/bin/cache/artifacts/material_fonts';
    await loadFont('Roboto', [
      for (final f in Directory(roboto).listSync())
        if (f.path.contains('/Roboto-') && f.path.endsWith('.ttf')) f.path,
    ]);
    await loadFont('serif', [
      '/usr/share/fonts/truetype/dejavu/DejaVuSerif.ttf',
      '/usr/share/fonts/truetype/dejavu/DejaVuSerif-Bold.ttf',
      '/usr/share/fonts/truetype/liberation/LiberationSerif-Italic.ttf',
    ]);
    // The app's own page fonts (flutter_test shows boxes unless they are loaded by hand).
    for (final (family, files) in [
      ('ScraplyHand', ['PatrickHand-Regular.ttf']),
      ('ScraplyInk', ['DancingScript.ttf']),
      ('ScraplySerif', ['Gelasio.ttf']),
      ('ScraplySans', ['Arimo.ttf']),
      ('ScraplyMono', ['Cousine-Regular.ttf', 'Cousine-Bold.ttf']),
    ]) {
      await loadFont(family, [for (final f in files) 'assets/fonts/$f']);
    }
    await loadFont('Manrope', ['assets/fonts/Manrope-400.ttf', 'assets/fonts/Manrope-600.ttf', 'assets/fonts/Manrope-700.ttf']);
    await loadFont('CormorantGaramond', ['assets/fonts/CormorantGaramond-600.ttf', 'assets/fonts/CormorantGaramond-700.ttf']);
    await loadFont('Caveat', ['assets/fonts/Caveat-400.ttf']);
    await loadFont('MaterialIcons', ['/opt/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf']);
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.setMockInitialValues({});
    backend = FakeBackend();
    backend.client;
    master = generateEncryptionKey();
    final pages = [
      JournalPage.first().copyWith((d) => d
        ..['pageName'] = 'Today'
        ..['title'] = 'Bugün hatırlamak istediğim…'
        ..['note'] = 'Sahilde uzun bir yürüyüş, limonata ve eski bir şarkı.\nAkşam güneşi çok güzeldi.'
        ..['joyTitle'] = 'little joys'),
      JournalPage.blank(2).copyWith((d) => d
        ..['template'] = 'todo'
        ..['templateTitle'] = 'To-do list'
        ..['title'] = 'Haftanın planı'
        ..['joysVisible'] = false
        ..['pattern'] = 'grid'
        ..['todoItems'] = [
          {'id': 1, 'text': 'Su iç', 'done': true},
          {'id': 2, 'text': 'Kitap oku', 'done': false},
          {'id': 3, 'text': 'Anneyi ara', 'done': false},
        ]),
    ];
    const covers = ['journal-3', 'journal-12', 'journal-7', 'journal-10'];
    const titles = ['Ağustos', 'Düğün anıları', 'Küçük şeyler', 'Rüya defteri'];
    const labels = ['yaz notları', 'bizim hikayemiz', 'her gün sihir', 'gece notları'];
    for (var i = 0; i < 4; i++) {
      await backend.addJournal(
        master,
        Book(id: '3333333$i-3333-4333-8333-333333333333', title: titles[i], tone: 'rose', label: labels[i], cover: covers[i]),
        pages,
      );
    }
  });

  Future<void> shoot(WidgetTester tester, String name, Widget screen,
      {ThemeMode mode = ThemeMode.light, SessionController? session, AppLanguage language = AppLanguage.tr, Future<void> Function()? before}) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final app = L10n(
      language: language,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: mode,
        home: screen,
      ),
    );
    await tester.runAsync(() async {
      await tester.pumpWidget(session == null ? app : SessionScope(controller: session, child: app));
      for (final image in find.byType(Image).evaluate()) {
        await precacheImage((image.widget as Image).image, image);
      }
      await Future<void>.delayed(const Duration(milliseconds: 400));
    });
    await tester.pump();
    await tester.runAsync(() async {
      for (final image in find.byType(Image).evaluate()) {
        await precacheImage((image.widget as Image).image, image);
      }
    });
    await tester.pump();
    if (before != null) await before();
    await tester.runAsync(() async {
      for (final image in find.byType(Image).evaluate()) {
        await precacheImage((image.widget as Image).image, image);
      }
    });
    await tester.pump();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/$name.png'));
  }

  testWidgets('auth', (t) => shoot(t, '1-giris', const AuthScreen()));
  testWidgets('library', (t) => shoot(t, '2-kutuphane', const LibraryScreen(), session: backend.session(master)));
  testWidgets('library dark',
      (t) => shoot(t, '3-kutuphane-koyu', const LibraryScreen(), session: backend.session(master), mode: ThemeMode.dark));
  testWidgets('library deck', (t) => shoot(t, 'kutuphane-deste', const LibraryScreen(), session: backend.session(master)));
  testWidgets('library deck dark',
      (t) => shoot(t, 'kutuphane-deste-koyu', const LibraryScreen(), session: backend.session(master), mode: ThemeMode.dark));
  testWidgets('shelf swipe', (t) async {
    await shoot(t, 'raf-kaydirilmis', const LibraryScreen(), session: backend.session(master), before: () async {
      await t.drag(find.byKey(const ValueKey('shelf')), const Offset(-200, 0));
      await t.pumpAndSettle();
    });
  });
  testWidgets('journal', (t) => shoot(t, '4-sayfa', const JournalScreen(book: Book(id: '33333330-3333-4333-8333-333333333333', title: 'Ağustos', tone: 'rose', label: '')),
      session: backend.session(master)));

  // Intro slides: page index 0-3, light and dark.
  for (var i = 0; i < 4; i++) {
    for (final dark in [false, true]) {
      testWidgets('onboarding $i${dark ? ' dark' : ''}', (t) async {
        final screen = OnboardingScreen(onFinish: (_) {}, onLanguageChanged: (_) {});
        await shoot(t, 'onb-${i + 1}${dark ? '-koyu' : ''}', screen, mode: dark ? ThemeMode.dark : ThemeMode.light, before: () async {
          for (var k = 0; k < i; k++) {
            await t.tap(find.byKey(const ValueKey('onboarding-next')));
            await t.pumpAndSettle();
          }
        });
      });
    }
  }

  // Template pages: habit, mood, weekly, vision board.
  for (var i = 0; i < 4; i++) {
    final template = ['habit', 'mood', 'weekly', 'vision'][i];
    final journalId = '4444444$i-4444-4444-8444-444444444444';
    testWidgets('template $template', (t) async {
      final page = JournalPage.blank(1).copyWith((d) {
        d['title'] = 'Aralık';
        applyTemplate(d, template);
        if (template == 'habit') {
          for (final n in [0, 1, 2, 4, 5, 9]) {
            toggleHabit(d, n);
          }
        } else if (template == 'mood') {
          for (var n = 0; n < 9; n++) {
            setMood(d, n, moodMarkers[n % 5]);
          }
        } else if (template == 'weekly') {
          setWeeklyNote(d, 0, 'Diş hekimi 10:00');
          setWeeklyNote(d, 2, 'Anneyle yemek');
          setWeeklyNote(d, 6, 'Dinlen');
        } else {
          final texts = ['5 km koş', 'Kuzey ışıklarını gör', 'Acil durum birikimi', 'Bir konsere git'];
          final areas = ['health', 'travel', 'money', 'fun'];
          for (var n = 0; n < 4; n++) {
            addVisionGoal(d, areas[n], id: n + 1);
            updateVisionGoal(d, n + 1, text: texts[n], done: n == 0);
          }
        }
      });
      final book = Book(id: journalId, title: 'Şablonlar', tone: 'sage', label: '');
      await t.runAsync(() => backend.addJournal(master, book, [page]));
      await shoot(t, 'sablon-$template', JournalScreen(book: book), session: backend.session(master));
    });
  }

  // The standalone vision board: one page, no page tools.
  testWidgets('standalone board', (t) async {
    final page = JournalPage.blank(1).copyWith((d) {
      applyTemplate(d, 'vision');
      d['pageName'] = 'Vision board';
      d['title'] = 'Vision board';
      for (var n = 0; n < 3; n++) {
        addVisionGoal(d, ['health', 'travel', 'fun'][n], id: n + 1);
        updateVisionGoal(d, n + 1, text: ['5 km koş', 'Kuzey ışıklarını gör', 'Bir konsere git'][n]);
      }
      d['freeTexts'] = [
        {'id': 1, 'text': 'Basılı tut, sürükle', 'x': 20, 'y': 18, 'rotation': -4, 'size': 22, 'z': 1},
      ];
    });
    final book = Book(id: '55555555-5555-4555-8555-555555555555', title: 'Vision board', tone: 'sage', label: '', extra: {'kind': 'board'});
    await t.runAsync(() => backend.addJournal(master, book, [page]));
    await shoot(t, 'hayal-panosu-tekli', JournalScreen(book: book, board: true), session: backend.session(master));
  });

  // Selected text: size, exact rotation, delete.
  testWidgets('rotate sheet', (t) async {
    final book = const Book(id: '33333331-3333-4333-8333-333333333333', title: 'Düğün anıları', tone: 'rose', label: '');
    await shoot(t, 'dondurme', JournalScreen(book: book), session: backend.session(master), before: () async {
      await t.tap(find.byKey(const ValueKey('add-free-text')));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const ValueKey('free-text-field')), 'Eğik duran not');
      await t.tap(find.text('Bitti'));
      await t.pumpAndSettle();
      await t.tap(find.text('Eğik duran not'));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const ValueKey('rotation-degrees')), '-12');
      await t.pumpAndSettle();
    });
  });

  // Writing: the page stays visible above the keyboard.
  testWidgets('writing panel', (t) async {
    const book = Book(id: '33333332-3333-4333-8333-333333333333', title: 'Küçük şeyler', tone: 'rose', label: '');
    await shoot(t, 'yazma', JournalScreen(book: book), session: backend.session(master), before: () async {
      await t.tap(find.byKey(const ValueKey('write-note')));
      await t.pumpAndSettle();
      t.view.viewInsets = const FakeViewPadding(bottom: 1000);
      addTearDown(t.view.resetViewInsets);
      await t.enterText(find.byKey(const ValueKey('page-writing')), 'Sahilde uzun bir yürüyüş, limonata ve eski bir şarkı.\nYazarken defterimi görüyorum.');
      await t.pumpAndSettle();
    });
  });

  // Photos keep their own proportions; frame styles and shapes.
  testWidgets('photos', (t) async {
    final images = await t.runAsync(() async => {
          'tall': await samplePhoto(300, 450, const Color(0xFFD98C9A), const Color(0xFF7A4B5A)),
          'wide': await samplePhoto(450, 300, const Color(0xFF8CB4D9), const Color(0xFF4B6A7A)),
          'square': await samplePhoto(360, 360, const Color(0xFFD9C48C), const Color(0xFF7A6A4B)),
        });
    Map<String, dynamic> photo(int id, String asset, double x, double y, double rot, String shape, String? frame, [num size = 150]) => {
          'id': id, 'assetId': asset, 'x': x, 'y': y, 'rotation': rot, 'framed': frame != null, 'z': id, 'size': size, 'shape': shape,
          'frameStyle': ?frame,
        };
    final page = JournalPage.blank(1).copyWith((d) {
      d['title'] = 'Anılar';
      d['note'] = '';
      d['joysVisible'] = false;
      d['photos'] = [
        photo(1, 'tall', 6, 8, -4, 'square', 'polaroid'),
        photo(2, 'wide', 44, 6, 5, 'square', 'tape'),
        photo(3, 'square', 8, 50, 3, 'round', 'thin', 120),
        photo(4, 'wide', 40, 34, -3, 'soft', 'film', 150),
        photo(5, 'tall', 56, 62, 6, 'square', null, 110),
      ];
    });
    await shoot(t, 'fotograflar', Scaffold(body: SafeArea(child: Center(child: PaperPage(page: page, index: 0, host: _PhotoHost(images!))))));
  });

  testWidgets('fonts', (t) async {
    await shoot(
      t,
      'yazi-tipleri',
      Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (final f in pageFonts) ...[
                Text(f, style: const TextStyle(fontSize: 12, color: Color(0xFF777777))),
                Text('Sahilde uzun bir yürüyüş, ğüşıöç İĞŞ 123', style: inkStyle(f, 22, const Color(0xFF66564B))),
                const SizedBox(height: 18),
              ],
            ]),
          ),
        ),
      ),
    );
  });
}
