// Cross-platform encryption compatibility.
//
// 1. Decrypts values written by the web app's lib/crypto.ts
//    (test/fixtures/web_fixtures.json, made by tool/make_web_fixtures.mjs).
// 2. Writes values with the Dart port and, when Node is available, decrypts
//    them with lib/crypto.ts (tool/verify_dart_fixtures.mjs).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pin_paper/crypto/journal_crypto.dart';

Map<String, dynamic> _map(Object? v) => Map<String, dynamic>.from(v as Map);

void main() {
  final web = jsonDecode(File('test/fixtures/web_fixtures.json').readAsStringSync()) as Map<String, dynamic>;

  group('web → mobile', () {
    late JournalKey master;
    late JournalKey journalKey;

    setUpAll(() async {
      master = await unwrapKey(_map(web['wrappedByPassword']), web['password'] as String);
      journalKey = await unwrapJournalKey(master, _map(web['wrappedKeyByMaster']));
    });

    test('password unlocks the web master key', () {
      expect(master.toBase64(), web['masterKeyRaw']);
    });

    test('recovery code unlocks the same master key', () async {
      final viaRecovery = await unwrapKey(_map(web['wrappedByRecovery']), web['recoveryCode'] as String);
      expect(viaRecovery.toBase64(), web['masterKeyRaw']);
    });

    test('journal key opens through fast, legacy and fast-only wraps', () async {
      expect(journalKey.toBase64(), web['journalKeyRaw']);
      final legacy = _map(web['wrappedKeyByMaster'])..remove('fast_wrap');
      expect((await unwrapJournalKey(master, legacy)).toBase64(), web['journalKeyRaw']);
      expect((await unwrapJournalKey(master, _map(web['wrappedKeyFastOnly']))).toBase64(), web['journalKeyRaw']);
    });

    test('metadata and page payload decrypt, including unknown fields', () async {
      expect(await decryptJson(_map(web['encryptedMetadata']), journalKey), web['metadata']);
      final page = await decryptJson(_map(web['encryptedPage']), journalKey);
      expect(page, web['page']);
      expect(page['futureWebOnlyField'], {'kept': true});
    });

    test('photo bytes decrypt', () async {
      final enc = _map(web['encryptedBinary']);
      final clear = await decryptBinary(base64.decode(enc['ciphertextBase64'] as String), enc['iv'] as String, journalKey);
      expect(base64.encode(clear), web['binaryBase64']);
    });

    test('wrong password fails closed', () async {
      expect(() => unwrapKey(_map(web['wrappedByPassword']), 'wrong'), throwsA(isA<JournalCryptoException>()));
    });
  });

  test('mobile → web', () async {
    const password = 'mobil şifre 📱';
    final account = await createAccountKeyBundle(password);
    final journal = await createJournalKeyBundle(account.masterKey);
    final metadata = {'title': 'Mobil defter', 'tone': 'sage', 'label': 'çay ☕', 'cover': 'journal-12'};
    final page = Map<String, dynamic>.from(web['page'] as Map)..['note'] = 'Telefondan yazıldı ✍️';
    final binary = List<int>.generate(3000, (i) => (i * 17 + 3) % 256);
    final encBinary = await encryptBinary(binary, journal.journalKey);
    final fixtures = {
      'generatedBy': 'mobile/lib/crypto/journal_crypto.dart',
      'password': password,
      'recoveryCode': account.recoveryCode,
      'masterKeyRaw': account.masterKey.toBase64(),
      'journalKeyRaw': journal.journalKey.toBase64(),
      'wrappedByPassword': account.wrappedByPassword,
      'wrappedByRecovery': account.wrappedByRecovery,
      'wrappedKeyByMaster': journal.wrappedByMaster,
      'metadata': metadata,
      'encryptedMetadata': await encryptJson(metadata, journal.journalKey),
      'page': page,
      'encryptedPage': await encryptJson(page, journal.journalKey),
      'binaryBase64': base64.encode(binary),
      'encryptedBinary': {'ciphertextBase64': base64.encode(encBinary.ciphertext), 'iv': encBinary.iv},
    };
    File('test/fixtures/dart_fixtures.json').writeAsStringSync('${const JsonEncoder.withIndent('  ').convert(fixtures)}\n');

    // Recovery code format matches the web: 26 Crockford base32 characters.
    expect(account.recoveryCode, matches(RegExp(r'^[0-9A-HJKMNP-TV-Z]{26}$')));
    expect(account.wrappedByPassword['iterations'], 600000);

    final node = Platform.environment['NODE_BINARY'] ?? 'node';
    ProcessResult result;
    try {
      result = await Process.run(node, ['--experimental-strip-types', 'tool/verify_dart_fixtures.mjs']);
    } on ProcessException {
      markTestSkipped('Node is not installed; run tool/verify_dart_fixtures.mjs manually.');
      return;
    }
    expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
  }, timeout: const Timeout(Duration(minutes: 3)));
}
