// Talks to a fake Supabase HTTP API to check the exact requests the mobile
// app sends: storage path, encrypted asset row, checked page RPC.
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pin_paper/crypto/journal_crypto.dart';
import 'package:pin_paper/data/asset_repository.dart';
import 'package:pin_paper/data/errors.dart';
import 'package:pin_paper/data/journal_page.dart';
import 'package:pin_paper/data/page_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const userId = '11111111-1111-4111-8111-111111111111';
const journalId = '22222222-2222-4222-8222-222222222222';

/// The file bytes of a multipart/form-data upload (storage_client sends one).
List<int> multipartFile(http.Request request) {
  final boundary = RegExp(r'boundary=(.+)$').firstMatch(request.headers['content-type']!)!.group(1)!;
  final body = request.bodyBytes;
  final text = latin1.decode(body);
  final fileHeader = text.indexOf('filename=');
  final start = text.indexOf('\r\n\r\n', fileHeader) + 4;
  final end = text.indexOf('\r\n--$boundary', start);
  return body.sublist(start, end);
}

void main() {
  late List<http.Request> requests;
  late http.Response Function(http.Request) respond;
  late PageRepository repo;
  final key = generateEncryptionKey();

  setUp(() {
    requests = [];
    final client = SupabaseClient(
      'https://example.supabase.co',
      'sb_publishable_test',
      httpClient: MockClient((request) async {
        requests.add(request);
        final r = respond(request);
        // The Supabase clients read response.request, as a real client sets it.
        return http.Response.bytes(r.bodyBytes, r.statusCode, headers: r.headers, request: request);
      }),
    );
    repo = PageRepository(client, AssetRepository(client));
  });

  http.Response json(Object body, [int status = 200]) =>
      http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

  test('load decrypts pages in position order', () async {
    final a = JournalPage.first();
    final b = JournalPage.blank(2);
    final body = {
      'revision': 7,
      'pages': [
        {'id': b.id, 'position': 1, 'encrypted_payload': await encryptJson(b.toPayload(), key), 'updated_at': ''},
        {'id': a.id, 'position': 0, 'encrypted_payload': await encryptJson(a.toPayload(), key), 'updated_at': ''},
      ],
    };
    respond = (_) => json(body);
    final snapshot = await repo.load(journalId, key);
    expect(snapshot.revision, 7);
    expect(snapshot.pages.map((p) => p.id), [a.id, b.id]);
    expect(requests.single.url.path, '/rest/v1/rpc/load_encrypted_journal_snapshot');
  });

  test('save uploads new photos, then sends the checked RPC', () async {
    final photoBytes = Uint8List.fromList(List.generate(64, (i) => i));
    final page = JournalPage.first().copyWith((d) => d['photos'] = [
          {'id': 1, 'x': 10, 'y': 20, 'rotation': 0, 'framed': true, 'z': 1, 'size': 180, 'shape': 'square', 'pendingUpload': 'tok-1', 'pendingMime': 'image/webp'},
        ]);
    respond = (request) {
      if (request.url.path.startsWith('/storage/v1/object/')) return json({'Key': 'x'});
      if (request.url.path == '/rest/v1/encrypted_assets') return http.Response('', 201);
      if (request.url.path == '/rest/v1/rpc/sync_encrypted_pages') return json(4);
      return http.Response('unexpected', 500);
    };
    final result = await repo.save(
      userId: userId,
      journalId: journalId,
      journalKey: key,
      pages: [page],
      expectedRevision: 3,
      readPending: (photo) async => (bytes: photoBytes, mimeType: 'image/webp'),
    );
    expect(result.revision, 4);

    final upload = requests.firstWhere((r) => r.url.path.startsWith('/storage/v1/object/'));
    final assetRow = jsonDecode(requests.firstWhere((r) => r.url.path == '/rest/v1/encrypted_assets').body) as Map;
    final assetId = assetRow['id'] as String;
    expect(upload.url.path, '/storage/v1/object/encrypted-journal-assets/$userId/$journalId/$assetId.bin');
    expect(assetRow['storage_path'], '$userId/$journalId/$assetId.bin');
    expect(assetRow['owner_id'], userId);
    final meta = await decryptJson(Map<String, dynamic>.from(assetRow['encrypted_metadata'] as Map), key) as Map;
    expect(meta['mimeType'], 'image/webp');
    expect(meta['name'], 'photo-1');
    // Storage receives the raw AES-GCM output as the uploaded file part.
    expect(await decryptBinary(multipartFile(upload), meta['iv'] as String, key), photoBytes);

    final rpc = jsonDecode(requests.last.body) as Map;
    expect(requests.last.url.path, '/rest/v1/rpc/sync_encrypted_pages');
    expect(rpc['p_expected_revision'], 3);
    expect(rpc['p_journal_id'], journalId);
    final record = (rpc['p_pages'] as List).single as Map;
    expect(record['id'], page.id);
    expect(record['position'], 0);
    final saved = await decryptJson(Map<String, dynamic>.from(record['encrypted_payload'] as Map), key) as Map;
    final savedPhoto = (saved['photos'] as List).single as Map;
    expect(savedPhoto['assetId'], assetId);
    expect(savedPhoto.containsKey('pendingUpload'), isFalse);
    expect(result.uploadedTokens, {'tok-1': assetId});
  });

  test('a revision conflict becomes JournalSyncConflictException', () async {
    respond = (_) => json({'code': 'P0001', 'message': 'journal_revision_conflict', 'details': null, 'hint': null}, 400);
    await expectLater(
      repo.save(
        userId: userId,
        journalId: journalId,
        journalKey: key,
        pages: [JournalPage.first()],
        expectedRevision: 2,
        readPending: (_) async => null,
      ),
      throwsA(isA<JournalSyncConflictException>()),
    );
  });

  test('a revision that is not expected+1 is rejected', () async {
    respond = (_) => json(9);
    await expectLater(
      repo.save(
        userId: userId,
        journalId: journalId,
        journalKey: key,
        pages: [JournalPage.first()],
        expectedRevision: 2,
        readPending: (_) async => null,
      ),
      throwsA(isA<JournalException>()),
    );
  });
}
