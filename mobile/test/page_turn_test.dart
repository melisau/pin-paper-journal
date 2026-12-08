import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pin_paper/features/journal/page_turn.dart';

void main() {
  Widget host(PageController pager, {bool reduce = false}) => MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: reduce),
          child: PageView.builder(
            controller: pager,
            itemCount: 3,
            itemBuilder: (context, i) => PageTurn(pager: pager, index: i, current: 0, child: Text('page $i')),
          ),
        ),
      );

  testWidgets('turning forward hinges the current page on its left edge', (tester) async {
    final pager = PageController();
    await tester.pumpWidget(host(pager));
    expect(find.text('page 0'), findsOneWidget);
    pager.jumpTo(300);
    await tester.pump();
    final mid = tester.widget<Opacity>(find.ancestor(of: find.text('page 0'), matching: find.byType(Opacity)).first);
    expect(mid.opacity, lessThan(1));
    await tester.pumpAndSettle();
    pager.animateToPage(1, duration: const Duration(milliseconds: 200), curve: Curves.linear);
    await tester.pumpAndSettle();
    expect(find.text('page 1'), findsOneWidget);
  });

  testWidgets('reduced motion keeps the plain slide', (tester) async {
    final pager = PageController();
    await tester.pumpWidget(host(pager, reduce: true));
    expect(find.byType(Transform), findsWidgets); // PageView's own transforms only
    expect(find.byType(IgnorePointer).evaluate().where((e) => (e.widget as IgnorePointer).ignoring).isEmpty, isTrue);
  });
}
