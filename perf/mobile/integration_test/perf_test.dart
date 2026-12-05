// Flutter performance scenarios for the Pin & Paper mobile app.
//
// Copied into mobile/integration_test/ by perf/mobile/install.sh, which also
// replaces APP_PACKAGE with the package name from mobile/pubspec.yaml.
// Run on a real device or emulator in profile mode (debug numbers mean nothing):
//
//   cd mobile
//   flutter drive --profile \
//     --driver=test_driver/perf_driver.dart \
//     --target=integration_test/perf_test.dart
//
// The scenarios look for these widget keys (see perf/mobile/README.md):
//   ValueKey('library-list')     scrollable list or grid of journals
//   ValueKey('journal-card-0')   first journal in the library
//   ValueKey('journal-page')     the open page canvas
//   ValueKey('page-writing')     the page's main text field
//   ValueKey('add-sticker')      button that places a sticker on the page
//   ValueKey('placed-sticker')   a sticker on the page (last one is dragged)
// A scenario whose key is missing is skipped and reported, not failed, so the
// suite can land before the app has every key.

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:APP_PACKAGE/main.dart' as app;

final skipped = <String>[];

Future<bool> has(WidgetTester tester, Key key, String scenario) async {
  await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 10));
  if (find.byKey(key).evaluate().isNotEmpty) return true;
  skipped.add('$scenario (missing $key)');
  return false;
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('Pin & Paper performance scenarios', (tester) async {
    // Startup: time from main() to the first frame the user sees.
    final startup = Stopwatch()..start();
    app.main();
    await tester.pump();
    await binding.waitUntilFirstFrameRasterized;
    startup.stop();
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 20));
    final firstFrame = <String, dynamic>{'timeToFirstFrameMs': startup.elapsedMilliseconds};

    const library = ValueKey('library-list');
    if (await has(tester, library, 'libraryScroll')) {
      await binding.watchPerformance(() async {
        for (var i = 0; i < 3; i++) {
          await tester.fling(find.byKey(library), const Offset(0, -600), 2500);
          await tester.pumpAndSettle();
          await tester.fling(find.byKey(library), const Offset(0, 600), 2500);
          await tester.pumpAndSettle();
        }
      }, reportKey: 'libraryScroll');
    }

    const firstJournal = ValueKey('journal-card-0');
    if (await has(tester, firstJournal, 'openJournal')) {
      final open = Stopwatch()..start();
      await tester.tap(find.byKey(firstJournal));
      await tester.pumpAndSettle(const Duration(milliseconds: 16), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 20));
      open.stop();
      firstFrame['openJournalMs'] = open.elapsedMilliseconds;
    }

    const writing = ValueKey('page-writing');
    if (await has(tester, writing, 'typing')) {
      await tester.tap(find.byKey(writing));
      await tester.pumpAndSettle();
      await binding.watchPerformance(() async {
        var text = '';
        for (final char in 'Today I walked by the sea and wrote down three little joys. '.split('')) {
          text += char;
          await tester.enterText(find.byKey(writing), text);
          await tester.pump(const Duration(milliseconds: 35));
        }
        await tester.pumpAndSettle();
      }, reportKey: 'typing');
    }

    const addSticker = ValueKey('add-sticker');
    const sticker = ValueKey('placed-sticker');
    if (await has(tester, addSticker, 'stickerDrag')) {
      for (var i = 0; i < 12; i++) {
        await tester.tap(find.byKey(addSticker));
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.pumpAndSettle();
      if (await has(tester, sticker, 'stickerDrag')) {
        await binding.watchPerformance(() async {
          final target = find.byKey(sticker).last;
          final gesture = await tester.startGesture(tester.getCenter(target));
          // 90 moves, one per frame, the same path shape as the web drag test.
          for (var step = 1; step <= 90; step++) {
            await gesture.moveBy(Offset(step.isEven ? 3 : 2, step < 45 ? 1 : -1));
            await tester.pump(const Duration(milliseconds: 16));
          }
          await gesture.up();
          await tester.pumpAndSettle();
        }, reportKey: 'stickerDrag');
      }
    }

    binding.reportData ??= <String, dynamic>{};
    binding.reportData!['startup'] = firstFrame;
    binding.reportData!['skipped'] = skipped;
  });
}
