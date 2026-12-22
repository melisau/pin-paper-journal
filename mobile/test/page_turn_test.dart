import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pin_paper/features/journal/page_curl.dart';
import 'package:pin_paper/features/journal/page_turn.dart';

void main() {
  Widget host(PageController pager, {bool reduce = false, TurnGrip? grip}) => MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: reduce),
          child: PageView.builder(
            controller: pager,
            itemCount: 3,
            itemBuilder: (context, i) => PageTurn(
              pager: pager,
              index: i,
              current: 0,
              grip: grip ?? TurnGrip(),
              turningPaper: const Color(0xFFFFFDF7),
              child: SizedBox.expand(child: Text('page $i')),
            ),
          ),
        ),
      );

  ClipPath clipOf(WidgetTester tester, int page) =>
      tester.widget<ClipPath>(find.ancestor(of: find.text('page $page'), matching: find.byType(ClipPath)).first);
  Finder curls() => find.byWidgetPredicate((w) => w is CustomPaint && w.foregroundPainter is CurlPainter);

  testWidgets('the page rolls over the next one, which shows only where it is uncovered', (tester) async {
    final pager = PageController();
    addTearDown(pager.dispose);
    await tester.pumpWidget(host(pager));
    expect(find.text('page 0'), findsOneWidget);
    expect(curls(), findsNothing);

    pager.jumpTo(300);
    await tester.pump();
    expect(curls(), findsOneWidget);
    expect(clipOf(tester, 0).clipBehavior, Clip.none, reason: 'the turning page lies below and is covered by the curl');
    expect(clipOf(tester, 1).clipBehavior, Clip.antiAlias);
    // Both lie in the same place: the slide of the pager is cancelled.
    expect(tester.getTopLeft(find.text('page 0')), tester.getTopLeft(find.text('page 1')));

    await tester.pumpAndSettle();
    pager.animateToPage(1, duration: const Duration(milliseconds: 200), curve: Curves.linear);
    await tester.pumpAndSettle();
    expect(find.text('page 1'), findsOneWidget);
    expect(curls(), findsNothing);
  });

  testWidgets('dragging back and letting go early leaves the page where it was', (tester) async {
    final pager = PageController();
    addTearDown(pager.dispose);
    await tester.pumpWidget(host(pager));
    final finger = await tester.startGesture(const Offset(780, 500));
    for (var i = 0; i < 6; i++) {
      await finger.moveBy(const Offset(-30, -2));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(curls(), findsOneWidget);
    for (var i = 0; i < 5; i++) {
      await finger.moveBy(const Offset(30, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await finger.up();
    await tester.pumpAndSettle();
    expect(pager.page, 0);
    expect(curls(), findsNothing);
  });

  testWidgets('reduced motion keeps the plain slide', (tester) async {
    final pager = PageController();
    addTearDown(pager.dispose);
    await tester.pumpWidget(host(pager, reduce: true));
    pager.jumpTo(300);
    await tester.pump();
    expect(curls(), findsNothing);
    expect(tester.getTopLeft(find.text('page 0')).dx, -300);
    expect(tester.getTopLeft(find.text('page 1')).dx, 500);
    expect(find.byType(IgnorePointer).evaluate().where((e) => (e.widget as IgnorePointer).ignoring).isEmpty, isTrue);
  });
}
