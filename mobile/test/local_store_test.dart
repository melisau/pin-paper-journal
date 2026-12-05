import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pin_paper/crypto/journal_crypto.dart';
import 'package:pin_paper/data/journal_page.dart';
import 'package:pin_paper/data/local_store.dart';

void main() {
  late Directory root;
  setUp(() => root = Directory.systemTemp.createTempSync('pin-paper-test'));
  tearDown(() => root.deleteSync(recursive: true));

  test('drafts are encrypted at rest and round-trip', () async {
    final store = LocalStore(root);
    final master = generateEncryptionKey();
    final page = JournalPage.first().copyWith((d) => d['note'] = 'gizli not');
    await store.writeDraft('u1', 'j1', master,
        LocalDraft(pages: [page], baseRevision: 4, pendingSync: true, updatedAt: DateTime.utc(2026, 12, 5)));

    final raw = File('${root.path}/drafts/u1/j1.json').readAsStringSync();
    expect(raw.contains('gizli'), isFalse);
    expect((jsonDecode(raw) as Map)['format'], 'encrypted-mobile-draft');

    final draft = await store.readDraft('u1', 'j1', master);
    expect(draft!.baseRevision, 4);
    expect(draft.pendingSync, isTrue);
    expect(draft.pages.single.id, page.id);
    expect(draft.pages.single.note, 'gizli not');

    // A different key (another account) cannot read it.
    expect(await store.readDraft('u1', 'j1', generateEncryptionKey()), isNull);
    await store.deleteDraft('u1', 'j1');
    expect(await store.readDraft('u1', 'j1', master), isNull);
  });

  test('pending photos are encrypted at rest', () async {
    final store = LocalStore(root);
    final master = generateEncryptionKey();
    final bytes = Uint8List.fromList(List.generate(500, (i) => i % 256));
    final token = await store.savePendingPhoto('u1', master, bytes);
    final onDisk = File('${root.path}/pending/u1/$token.bin').readAsBytesSync();
    expect(onDisk, isNot(equals(bytes)));
    expect(await store.readPendingPhoto('u1', master, token), bytes);
    await store.deletePendingPhoto('u1', token);
    expect(await store.readPendingPhoto('u1', master, token), isNull);
  });
}
