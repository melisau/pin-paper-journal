import 'package:material_ui/material_ui.dart';

import 'core/l10n.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/tokens.dart';
import 'features/auth/auth_screen.dart';
import 'features/auth/recovery_code_screen.dart';
import 'features/auth/unlock_screen.dart';
import 'features/library/library_screen.dart';
import 'features/onboarding/onboarding_screen.dart';
import 'state/session_controller.dart';

class PinPaperApp extends StatelessWidget {
  const PinPaperApp({super.key, required this.session});

  final SessionController session;

  @override
  Widget build(BuildContext context) {
    return SessionScope(
      controller: session,
      child: ListenableBuilder(
        listenable: session,
        builder: (context, _) => L10n(
          language: session.language,
          child: MaterialApp(
            title: 'Pin & Paper',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light(),
            darkTheme: AppTheme.dark(),
            themeMode: session.themeMode,
            builder: (context, child) => L10n(language: session.language, child: child!),
            home: AnimatedSwitcher(
              duration: Motion.panel,
              child: switch (session.status) {
                SessionStatus.starting => const _Splash(),
                SessionStatus.signedOut when !session.onboardingDone => OnboardingScreen(
                    onFinish: (signup) => session.completeOnboarding(signup: signup),
                    onLanguageChanged: session.setLanguage,
                  ),
                SessionStatus.signedOut => AuthScreen(
                    key: ValueKey('auth-${session.authStartsWithSignup}'),
                    initialSignup: session.authStartsWithSignup,
                  ),
                SessionStatus.locked => const UnlockScreen(),
                SessionStatus.unlocked when session.pendingRecoveryCode != null =>
                  RecoveryCodeScreen(code: session.pendingRecoveryCode!),
                SessionStatus.unlocked => const LibraryScreen(),
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) => const Scaffold(body: Center(child: CircularProgressIndicator()));
}

/// Shown when the app was built without --dart-define Supabase settings.
class MissingConfigApp extends StatelessWidget {
  const MissingConfigApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(
          body: SafeArea(
            child: Padding(
              padding: EdgeInsets.all(Space.s3),
              child: Center(
                child: Text(
                  'Supabase is not configured.\n\nRun with --dart-define=SUPABASE_URL=… '
                  '--dart-define=SUPABASE_PUBLISHABLE_KEY=… (the same values as the web app).',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
        ),
      );
}
