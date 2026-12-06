// A tiny in-memory Supabase REST/RPC/Storage stand-in for widget tests and
// the screenshot harness. It stores exactly what the app sends.
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pin_paper/crypto/journal_crypto.dart';
import 'package:pin_paper/data/journal_page.dart';
import 'package:pin_paper/data/local_store.dart';
import 'package:pin_paper/state/session_controller.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const testUserId = '11111111-1111-4111-8111-111111111111';

class FakeBackend {
  final journals = <Map<String, dynamic>>[];
  final pages = <String, List<Map<String, dynamic>>>{};
  final revisions = <String, int>{};
  int conflictsToRaise = 0;
  final calls = <String>[];
  bool accountDeleted = false;
  bool wrongPassword = false;

  /// Deleted journals whose Storage cleanup is still open (id, storage_paths).
  final pendingDeletions = <Map<String, dynamic>>[];
  final removedStoragePaths = <String>[];

  /// The account's `user_key_bundles` row, as stored.
  Map<String, dynamic>? keyBundle;
  String? authPassword;
  final resetEmails = <Map<String, dynamic>>[];

  late final SupabaseClient client = SupabaseClient(
    'https://example.supabase.co',
    'sb_publishable_test',
    httpClient: MockClient((request) async {
      final r = _handle(request);
      return http.Response.bytes(r.bodyBytes, r.statusCode, headers: r.headers, request: request);
    }),
  );

  http.Response _json(Object? body, [int status = 200]) =>
      http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

  static const _user = {
    'id': testUserId,
    'aud': 'authenticated',
    'email': 'melis@example.com',
    'app_metadata': {},
    'user_metadata': {},
    'created_at': '2026-01-01T00:00:00Z',
  };

  http.Response _handle(http.Request request) {
    final path = request.url.path;
    calls.add('${request.method} $path');
    if (path == '/rest/v1/journals' && request.method == 'GET') {
      final id = request.url.queryParameters['id']?.replaceFirst('eq.', '');
      final rows = id == null ? journals : journals.where((j) => j['id'] == id).toList();
      final single = request.headers['Accept']?.contains('vnd.pgrst.object') ?? false;
      return _json(single ? rows.first : rows);
    }
    if (path == '/rest/v1/journals' && request.method == 'PATCH') return _json(null, 204);
    if (path == '/auth/v1/token') {
      if (wrongPassword) {
        return _json({'error': 'invalid_grant', 'error_description': 'Invalid login credentials'}, 400);
      }
      return _json({
        'access_token': 'a.b.c',
        'token_type': 'bearer',
        'expires_in': 3600,
        'refresh_token': 'r',
        'user': _user,
      });
    }
    if (path == '/auth/v1/logout') return _json(null, 204);
    if (path == '/auth/v1/user' && request.method == 'PUT') {
      authPassword = (jsonDecode(request.body) as Map)['password'] as String?;
      return _json(_user);
    }
    if (path == '/auth/v1/recover') {
      resetEmails.add({...Map<String, dynamic>.from(jsonDecode(request.body) as Map), 'query': request.url.query});
      return _json({});
    }
    if (path == '/rest/v1/user_key_bundles') {
      if (request.method == 'GET') {
        final single = request.headers['Accept']?.contains('vnd.pgrst.object') ?? false;
        return single ? _json(keyBundle) : _json(keyBundle == null ? [] : [keyBundle]);
      }
      final body = jsonDecode(request.body);
      final row = Map<String, dynamic>.from((body is List ? body.first : body) as Map);
      keyBundle = request.method == 'PATCH' ? {...?keyBundle, ...row} : row;
      return _json(null, 201);
    }
    if (path == '/rest/v1/rpc/delete_encrypted_journal_with_cleanup') {
      final id = (jsonDecode(request.body) as Map)['p_journal_id'] as String;
      journals.removeWhere((j) => j['id'] == id);
      return _json(null);
    }
    if (path == '/rest/v1/pending_journal_asset_deletions') return _json(pendingDeletions);
    if (path == '/rest/v1/rpc/finish_journal_asset_deletion') {
      final id = (jsonDecode(request.body) as Map)['p_job_id'];
      pendingDeletions.removeWhere((j) => j['id'] == id);
      return _json(null, 204);
    }
    if (request.method == 'DELETE' && path.startsWith('/storage/v1/object/')) {
      final prefixes = (jsonDecode(request.body) as Map)['prefixes'] as List;
      removedStoragePaths.addAll(prefixes.cast<String>());
      return _json([]);
    }
    if (path.startsWith('/storage/v1/object/list/')) return _json([]);
    if (path == '/rest/v1/rpc/delete_own_account') {
      accountDeleted = true;
      return _json(null, 204);
    }
    if (path == '/rest/v1/rpc/encrypted_storage_usage') {
      return _json([
        {'used_bytes': 18 * 1024 * 1024, 'quota_bytes': 250 * 1024 * 1024},
      ]);
    }
    if (path == '/rest/v1/rpc/load_encrypted_journal_snapshot') {
      final id = (jsonDecode(request.body) as Map)['p_journal_id'] as String;
      return _json({'revision': revisions[id] ?? 0, 'pages': pages[id] ?? []});
    }
    if (path == '/rest/v1/rpc/sync_encrypted_pages') {
      final body = jsonDecode(request.body) as Map;
      final id = body['p_journal_id'] as String;
      if (conflictsToRaise > 0 || body['p_expected_revision'] != (revisions[id] ?? 0)) {
        conflictsToRaise = conflictsToRaise > 0 ? conflictsToRaise - 1 : 0;
        return _json({'code': 'P0001', 'message': 'journal_revision_conflict'}, 400);
      }
      pages[id] = [for (final p in body['p_pages'] as List) Map<String, dynamic>.from(p as Map)..['updated_at'] = ''];
      revisions[id] = (revisions[id] ?? 0) + 1;
      return _json(revisions[id]);
    }
    return http.Response('not faked: ${request.method} $path', 500);
  }

  /// Adds an encrypted journal exactly as the web would store it.
  Future<void> addJournal(JournalKey master, Book book, List<JournalPage> content, {int revision = 1}) async {
    final bundle = await createJournalKeyBundle(master);
    journals.add({
      'id': book.id,
      'encrypted_metadata': await encryptJson(book.toMetadata(), bundle.journalKey),
      'wrapped_key_by_master': bundle.wrappedByMaster,
    });
    pages[book.id] = [
      for (var i = 0; i < content.length; i++)
        {
          'id': content[i].id,
          'position': i,
          'encrypted_payload': await encryptJson(content[i].toPayload(), bundle.journalKey),
          'updated_at': '',
        },
    ];
    revisions[book.id] = revision;
  }

  SessionController session(JournalKey master) {
    final dir = Directory.systemTemp.createTempSync('pin-paper-widget');
    return SessionController(client, localStore: LocalStore(dir))
      ..debugUnlock(testUserId, master, email: 'melis@example.com');
  }
}
