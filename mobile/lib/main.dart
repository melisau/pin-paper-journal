import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/config.dart';
import 'state/session_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // cryptography_flutter registers itself: AES-GCM and PBKDF2 (600 000
  // rounds) run natively on Android and iOS.
  if (!AppConfig.isConfigured) {
    runApp(const MissingConfigApp());
    return;
  }
  await Supabase.initialize(url: AppConfig.supabaseUrl, publishableKey: AppConfig.supabasePublishableKey);
  final session = SessionController(Supabase.instance.client);
  runApp(PinPaperApp(session: session));
  await session.start();
}
