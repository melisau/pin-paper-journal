// Starts the app through its normal entry point (sign-in screen for a fresh
// install). install.sh uses this when no seeded launcher fits the app.
import 'package:APP_PACKAGE/main.dart' as app;

/// Returns the step that starts the app; startup time is measured around it.
Future<void Function()> prepareForPerf() async => () => app.main();
