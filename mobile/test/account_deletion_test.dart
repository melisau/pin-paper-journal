import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pin_paper/crypto/journal_crypto.dart';
import 'package:pin_paper/data/account_repository.dart';
import 'package:pin_paper/data/journal_page.dart';
import 'package:pin_paper/features/settings/settings_sheet.dart';
import 'package:pin_paper/state/session_controller.dart';

import 'app_flow_test.dart' show host;
import 'support/fake_backend.dart';

void main() {
  late FakeBackend backend;
  late JournalKey master;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    backend = FakeBackend();
    backend.client;
    master = generateEncryptionKey();
    await backend.addJournal(master, const Book(id: 'j1', title: 'August', tone: 'rose', label: 'summer'), [
      JournalPage.first(),
    ]);
  });

  test('deletes journals then the account, and locks the session', () async {
    final session = backend.session(master);
    await session.deleteAccount('correct-password');
    expect(backend.journals, isEmpty);
    expect(backend.accountDeleted, isTrue);
    expect(session.status, SessionStatus.signedOut);
    final order = backend.calls;
    expect(
      order.indexOf('POST /rest/v1/rpc/delete_encrypted_journal_with_cleanup'),
      lessThan(order.indexOf('POST /rest/v1/rpc/delete_own_account')),
    );
  });

  test('a wrong password deletes nothing', () async {
    backend.wrongPassword = true;
    final session = backend.session(master);
    await expectLater(session.deleteAccount('nope'), throwsA(isA<WrongPasswordException>()));
    expect(backend.journals, hasLength(1));
    expect(backend.accountDeleted, isFalse);
    expect(session.status, SessionStatus.unlocked);
  });

  testWidgets('settings dialog needs the password and the confirmation', (tester) async {
    final session = backend.session(master);
    await tester.pumpWidget(
      host(
        session,
        Builder(
          builder: (context) => Scaffold(
            body: TextButton(onPressed: () => showSettingsSheet(context), child: const Text('open')),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('delete-account')));
    await tester.tap(find.byKey(const ValueKey('delete-account')));
    await tester.pumpAndSettle();
    FilledButton submit() => tester.widget<FilledButton>(find.byKey(const ValueKey('delete-submit')));
    expect(submit().onPressed, isNull);
    await tester.enterText(find.byKey(const ValueKey('delete-password')), 'pw');
    await tester.pump();
    expect(submit().onPressed, isNull, reason: 'confirmation still missing');
    await tester.tap(find.byKey(const ValueKey('delete-confirm')));
    await tester.pump();
    expect(submit().onPressed, isNotNull);
  });
}
