// Starts the Pin & Paper app signed in against the in-memory backend from
// mobile/test/support/fake_backend.dart, with 12 journals so the library
// scrolls and the first journal has a page to edit. No network or secrets.
import 'package:material_ui/material_ui.dart';
import 'package:pin_paper/app.dart';
import 'package:pin_paper/crypto/journal_crypto.dart';
import 'package:pin_paper/data/journal_page.dart';

import '../test/support/fake_backend.dart';

/// Seeds the backend (not timed), then returns the step that starts the app.
Future<void Function()> prepareForPerf() async {
  WidgetsFlutterBinding.ensureInitialized();
  final backend = FakeBackend();
  final master = generateEncryptionKey();
  const tones = ['rose', 'blue', 'sage', 'butter'];
  for (var i = 0; i < 12; i++) {
    final id = '33333333-3333-4333-8333-${i.toString().padLeft(12, '0')}';
    final page = JournalPage.first().copyWith((d) => d
      ..['title'] = 'Perf journal ${i + 1}'
      ..['note'] = 'Waves and lemonade.');
    await backend.addJournal(master, Book(id: id, title: 'Journal ${i + 1}', tone: tones[i % tones.length], label: 'perf'), [page]);
  }
  return () => runApp(PinPaperApp(session: backend.session(master)));
}
