// Lost or unsaved recovery codes: the save step, a new code from Settings,
// and the "I don't have my recovery code" fresh vault.
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pin_paper/core/l10n.dart';
import 'package:pin_paper/crypto/journal_crypto.dart';
import 'package:pin_paper/data/journal_page.dart';
import 'package:pin_paper/data/local_store.dart';
import 'package:pin_paper/features/auth/recover_screen.dart';
import 'package:pin_paper/features/auth/recovery_code_screen.dart';
import 'package:pin_paper/features/auth/reset_vault_screen.dart';
import 'package:pin_paper/state/session_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_flow_test.dart' show host;
import 'support/fake_backend.dart';

void main() {
  late FakeBackend backend;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    backend = FakeBackend();
    backend.client; // created outside the widget tests' fake clock
  });

  group('recovery code format', () {
    test('groups for display and reads back with spaces and line breaks', () {
      const code = 'abcdEFGHijkl-_9';
      expect(formatRecoveryCode(code), 'abcd EFGH ijkl -_9');
      expect(normalizeRecoveryCode(' abcd EFGH\nijkl -_9 '), code);
    });

    test('new codes are 26 easy-to-read characters; typing slips are forgiven (same as web)', () {
      expect(createRecoveryCode(), matches(RegExp(r'^[0-9A-HJKMNP-TV-Z]{26}$')));
      expect(formatRecoveryCode(createRecoveryCode()).split(' '), hasLength(7));
      expect(normalizeRecoveryCode('abcd-efgh-jkmn-pqrs-tvwx-yz01-oi'), 'ABCDEFGHJKMNPQRSTVWXYZ0101');
      expect(normalizeRecoveryCode(' abcd efgh\njkmn pqrs tvwx yz01 ol '), 'ABCDEFGHJKMNPQRSTVWXYZ0101');
    });

    test('older 43-character codes are kept as typed', () {
      const legacy = 'aB3-_xYz0OlIaB3-_xYz0OlIaB3-_xYz0OlIaB3-_xY';
      expect(normalizeRecoveryCode(formatRecoveryCode(legacy)), legacy);
    });
  });

  test('Settings: a new recovery code opens the same master key; the password wrap is untouched', () async {
    final master = generateEncryptionKey();
    final passwordWrap = await wrapKey(master, 'correct-password');
    backend.keyBundle = {
      'user_id': testUserId,
      'wrapped_by_password': passwordWrap,
      'wrapped_by_recovery': {'old': true},
    };
    final session = backend.session(master);

    await session.rotateRecoveryCode('correct-password');

    final code = session.pendingRecoveryCode!;
    expect(backend.keyBundle!['wrapped_by_password'], passwordWrap);
    final opened = await unwrapKey(
      Map<String, dynamic>.from(backend.keyBundle!['wrapped_by_recovery'] as Map),
      formatRecoveryCode(code).replaceAll(' ', ''),
    );
    expect(opened.toBase64(), master.toBase64());
    expect(session.recoveryUnconfirmed, isTrue);
    expect((await SharedPreferences.getInstance()).getString(recoveryUnconfirmedKey(testUserId)), isNotNull);

    await session.acknowledgeRecoveryCode();
    expect(session.pendingRecoveryCode, isNull);
    expect(session.recoveryUnconfirmed, isFalse);
    expect((await SharedPreferences.getInstance()).getString(recoveryUnconfirmedKey(testUserId)), isNull);
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('first sign-in: no save screen, only a reminder for later', () async {
    backend.keyBundle = null;
    final session = backend.session(generateEncryptionKey());
    await session.unlock('correct-password');
    expect(backend.keyBundle, isNotNull);
    expect(session.pendingRecoveryCode, isNull);
    expect(session.recoveryUnconfirmed, isTrue);
    expect((await SharedPreferences.getInstance()).getString(recoveryUnconfirmedKey(testUserId)), isNotNull);
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('Settings: a wrong password changes nothing', () async {
    backend.wrongPassword = true;
    backend.keyBundle = {
      'user_id': testUserId,
      'wrapped_by_password': {'w': 1},
      'wrapped_by_recovery': {'r': 1},
    };
    final session = backend.session(generateEncryptionKey());
    await expectLater(session.rotateRecoveryCode('nope'), throwsA(anything));
    expect(backend.keyBundle!['wrapped_by_recovery'], {'r': 1});
    expect(session.pendingRecoveryCode, isNull);
  });

  test('lost code: deletes the old journals, sets the password and starts a fresh vault', () async {
    final oldMaster = generateEncryptionKey();
    await backend.addJournal(oldMaster, const Book(id: 'j1', title: 'August', tone: 'rose', label: 'summer'), [
      JournalPage.first(),
    ]);
    backend.keyBundle = {
      'user_id': testUserId,
      'wrapped_by_password': {'old': 1},
      'wrapped_by_recovery': {'old': 2},
    };
    final session = SessionController(
      backend.client,
      localStore: LocalStore(Directory.systemTemp.createTempSync('pp-reset')),
    );

    await session.startFreshVault(
      email: 'melis@example.com',
      currentPassword: 'still-valid-pw',
      newPassword: 'brand-new-password',
    );

    expect(backend.journals, isEmpty);
    expect(backend.authPassword, 'brand-new-password');
    final order = backend.calls;
    expect(
      order.indexOf('PUT /auth/v1/user'),
      lessThan(order.indexOf('POST /rest/v1/rpc/delete_encrypted_journal_with_cleanup')),
    );
    expect(
      order.indexOf('POST /rest/v1/rpc/delete_encrypted_journal_with_cleanup'),
      lessThan(order.lastIndexOf('POST /rest/v1/user_key_bundles')),
    );
    final bundle = backend.keyBundle!;
    final byPassword = await unwrapKey(
      Map<String, dynamic>.from(bundle['wrapped_by_password'] as Map),
      'brand-new-password',
    );
    final byCode = await unwrapKey(
      Map<String, dynamic>.from(bundle['wrapped_by_recovery'] as Map),
      session.pendingRecoveryCode!,
    );
    expect(byPassword.toBase64(), byCode.toBase64());
    expect(byPassword.toBase64(), isNot(oldMaster.toBase64()));
    expect(session.masterKey.toBase64(), byPassword.toBase64());
    expect(session.status, SessionStatus.unlocked);
    expect(session.recoveryUnconfirmed, isTrue);
  }, timeout: const Timeout(Duration(minutes: 2)));

  testWidgets('save step: one share enables continue, no typing', (tester) async {
    final session = backend.session(generateEncryptionKey());
    String? shared;
    final previous = shareRecoveryCode;
    shareRecoveryCode = (text) async => shared = text;
    addTearDown(() => shareRecoveryCode = previous);
    await tester.pumpWidget(host(session, const RecoveryCodeScreen(code: 'abcdEFGHijklMNOP')));
    expect(find.text('abcd EFGH ijkl MNOP'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    FilledButton next() => tester.widget<FilledButton>(find.byKey(const ValueKey('recovery-continue')));
    expect(next().onPressed, isNull);
    await tester.tap(find.byKey(const ValueKey('recovery-share')));
    await tester.pump();
    expect(shared, contains('abcd EFGH ijkl MNOP'));
    expect(next().onPressed, isNotNull);
  });

  testWidgets('save step: "Remind me later" hides it and keeps the reminder', (tester) async {
    final session = backend.session(generateEncryptionKey());
    session.pendingRecoveryCode = 'abcdEFGHijklMNOP';
    session.recoveryUnconfirmed = true;
    await tester.pumpWidget(host(session, const RecoveryCodeScreen(code: 'abcdEFGHijklMNOP')));
    await tester.ensureVisible(find.byKey(const ValueKey('recovery-later')));
    await tester.tap(find.byKey(const ValueKey('recovery-later')));
    await tester.pump();
    expect(session.pendingRecoveryCode, isNull);
    expect(session.recoveryUnconfirmed, isTrue);
  });

  testWidgets('recover screen explains the code and offers the lost-code path', (tester) async {
    final session = backend.session(generateEncryptionKey());
    await tester.pumpWidget(host(session, const RecoverScreen(email: 'melis@example.com')));
    expect(find.text('Where is my recovery code?'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('no-recovery-code')));
    await tester.tap(find.byKey(const ValueKey('no-recovery-code')));
    await tester.pumpAndSettle();
    expect(find.byType(ResetVaultScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('reset-warning')), findsOneWidget);
  });

  testWidgets('reset needs the checkbox and the Turkish confirmation word', (tester) async {
    final session = backend.session(generateEncryptionKey());
    await tester.pumpWidget(
      host(session, const ResetVaultScreen(email: 'melis@example.com'), language: AppLanguage.tr),
    );
    expect(find.text('Kod olmadan baştan başla'), findsOneWidget);
    Widget submit() => tester.widget(find.byKey(const ValueKey('reset-submit')));
    expect((submit() as ButtonStyleButton).onPressed, isNull);
    await tester.ensureVisible(find.byKey(const ValueKey('reset-understood')));
    await tester.tap(find.byKey(const ValueKey('reset-understood')));
    await tester.enterText(find.byKey(const ValueKey('reset-word')), 'sil');
    await tester.pump();
    expect((submit() as ButtonStyleButton).onPressed, isNotNull);
    await tester.enterText(find.byKey(const ValueKey('reset-word')), 'sl');
    await tester.pump();
    expect((submit() as ButtonStyleButton).onPressed, isNull);
  });
}
