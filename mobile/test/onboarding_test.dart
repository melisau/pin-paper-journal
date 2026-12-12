// First-launch intro: paging, skip, the two final actions, Turkish copy,
// reduced motion, and that finishing it is remembered.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pin_paper/core/l10n.dart';
import 'package:pin_paper/core/theme/app_theme.dart';
import 'package:pin_paper/features/auth/auth_screen.dart';
import 'package:pin_paper/features/onboarding/onboarding_screen.dart';
import 'package:pin_paper/state/session_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_backend.dart';

Widget host(Widget child, {AppLanguage language = AppLanguage.en, ThemeMode mode = ThemeMode.light}) => L10n(
      language: language,
      child: MaterialApp(theme: AppTheme.light(), darkTheme: AppTheme.dark(), themeMode: mode, home: child),
    );

void main() {
  testWidgets('pages through every slide with Next and ends on the two account actions', (tester) async {
    bool? result;
    await tester.pumpWidget(host(OnboardingScreen(onFinish: (signup) => result = signup)));
    for (final slide in onboardingSlides.take(onboardingSlides.length - 1)) {
      expect(find.text(slide.title), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('onboarding-next')));
      await tester.pumpAndSettle();
    }
    expect(find.text(onboardingSlides.last.title), findsOneWidget);
    expect(find.byKey(const ValueKey('onboarding-next')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('onboarding-signup')));
    await tester.pumpAndSettle();
    expect(result, isTrue);
  });

  testWidgets('skip finishes at once and goes to sign-in', (tester) async {
    final results = <bool>[];
    await tester.pumpWidget(host(OnboardingScreen(onFinish: results.add)));
    await tester.tap(find.byKey(const ValueKey('onboarding-skip')));
    await tester.tap(find.byKey(const ValueKey('onboarding-skip')));
    await tester.pump();
    expect(results, [false], reason: 'a double tap must not finish twice');
  });

  testWidgets('swiping moves between slides and the back button returns', (tester) async {
    await tester.pumpWidget(host(OnboardingScreen(onFinish: (_) {})));
    await tester.fling(find.byKey(const ValueKey('onboarding-pages')), const Offset(-400, 0), 1200);
    await tester.pumpAndSettle();
    expect(find.text(onboardingSlides[1].title), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text(onboardingSlides[0].title), findsOneWidget);
  });

  testWidgets('the last slide offers sign-in for existing accounts', (tester) async {
    bool? result;
    await tester.pumpWidget(host(OnboardingScreen(onFinish: (signup) => result = signup)));
    final dots = find.bySemanticsLabel('Step 4 of 4');
    await tester.tap(dots.last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('onboarding-signin')));
    expect(result, isFalse);
  });

  testWidgets('speaks Turkish and switches language from the toggle', (tester) async {
    AppLanguage? picked;
    await tester.pumpWidget(host(
      OnboardingScreen(onFinish: (_) {}, onLanguageChanged: (l) => picked = l),
      language: AppLanguage.tr,
    ));
    expect(find.text('Anıların küçük bir yuvayı hak ediyor'), findsOneWidget);
    expect(find.text('Atla'), findsOneWidget);
    expect(find.text('İleri'), findsOneWidget);
    await tester.tap(find.text('EN'));
    expect(picked, AppLanguage.en);
  });

  testWidgets('every intro string has a Turkish translation', (tester) async {
    for (final slide in onboardingSlides) {
      expect(translate(AppLanguage.tr, slide.title), isNot(slide.title));
      expect(translate(AppLanguage.tr, slide.body), isNot(slide.body));
    }
    for (final s in ['Skip', 'Next', 'Back', 'I already have an account', 'Step {current} of {total}']) {
      expect(translate(AppLanguage.tr, s), isNot(s), reason: s);
    }
  });

  testWidgets('works with reduced motion, dark theme and a small phone with large text', (tester) async {
    tester.view.physicalSize = const Size(320 * 2, 568 * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MediaQuery(
      data: const MediaQueryData(size: Size(320, 568), disableAnimations: true, textScaler: TextScaler.linear(1.6)),
      child: host(OnboardingScreen(onFinish: (_) {}), mode: ThemeMode.dark),
    ));
    await tester.tap(find.byKey(const ValueKey('onboarding-next')));
    await tester.pump();
    expect(find.text(onboardingSlides[1].title), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('finishing the intro is saved so it shows only once', () async {
    SharedPreferences.setMockInitialValues({});
    final session = SessionController(FakeBackend().client);
    expect(session.authStartsWithSignup, isFalse);
    await session.completeOnboarding(signup: true);
    expect(session.onboardingDone, isTrue);
    expect(session.authStartsWithSignup, isTrue);
    expect((await SharedPreferences.getInstance()).getBool(onboardingKey), isTrue);
  });

  testWidgets('auth screen can open on Create account', (tester) async {
    await tester.pumpWidget(host(const AuthScreen(initialSignup: true)));
    expect(find.widgetWithText(FilledButton, 'Create account'), findsOneWidget);
  });
}
