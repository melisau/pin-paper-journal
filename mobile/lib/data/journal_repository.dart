/// Journal list, creation, rename and deletion (web: lib/journal-repository.ts).
library;

import 'package:supabase_flutter/supabase_flutter.dart';

import '../crypto/journal_crypto.dart';
import 'errors.dart';
import 'journal_page.dart';

const assetBucket = 'encrypted-journal-assets';

class JournalRepository {
  JournalRepository(this._client);

  final SupabaseClient _client;
  final Map<String, JournalKey> _keys = {};

  void clearKeys() => _keys.clear();

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on PostgrestException catch (e) {
      throwServerError(e.message);
    } on StorageException catch (e) {
      throwServerError(e.message);
    }
  }

  Future<List<Book>> list(JournalKey master) => _guard(() async {
        final rows = await _client
            .from('journals')
            .select('id, encrypted_metadata, wrapped_key_by_master')
            .order('created_at', ascending: true);
        final books = <Book>[];
        for (final row in rows) {
          final id = row['id'] as String;
          final wrapped = Map<String, dynamic>.from(row['wrapped_key_by_master'] as Map);
          try {
            final key = await unwrapJournalKey(master, wrapped);
            _keys[id] = key;
            final metadata = await decryptJson(Map<String, dynamic>.from(row['encrypted_metadata'] as Map), key);
            books.add(Book.fromMetadata(id, Map<String, dynamic>.from(metadata as Map)));
            await _upgradeWrap(id, master, key, wrapped);
          } on JournalCryptoException {
            books.add(Book(id: id, title: 'Locked journal', tone: 'rose', label: 'could not be opened'));
          }
        }
        return books;
      });

  /// Same upgrade the web does: add the fast wrap, or restore the legacy one,
  /// without touching the journal key or its content.
  Future<void> _upgradeWrap(String id, JournalKey master, JournalKey key, Map<String, dynamic> wrapped) async {
    try {
      if (wrapped['kdf'] == 'AES-GCM-MASTER') {
        final full = await addLegacyJournalWrap(master, key, wrapped);
        await _client.from('journals').update({'wrapped_key_by_master': full}).eq('id', id);
      } else if (wrapped['fast_wrap'] == null) {
        final fast = await rewrapJournalKeyForMaster(master, key);
        await _client.from('journals').update({'wrapped_key_by_master': {...wrapped, 'fast_wrap': fast}}).eq('id', id);
      }
    } catch (_) {
      // The existing wrapper stays readable if the upgrade fails.
    }
  }

  Future<JournalKey> journalKey(JournalKey master, String journalId) => _guard(() async {
        final cached = _keys[journalId];
        if (cached != null) return cached;
        final row = await _client.from('journals').select('wrapped_key_by_master').eq('id', journalId).single();
        final key = await unwrapJournalKey(master, Map<String, dynamic>.from(row['wrapped_key_by_master'] as Map));
        _keys[journalId] = key;
        return key;
      });

  Future<Book> create(String userId, JournalKey master, Book draft) => _guard(() async {
        final bundle = await createJournalKeyBundle(master);
        final metadata = draft.toMetadata();
        final row = await _client
            .from('journals')
            .insert({
              'owner_id': userId,
              'encrypted_metadata': await encryptJson(metadata, bundle.journalKey),
              'wrapped_key_by_master': bundle.wrappedByMaster,
            })
            .select('id')
            .single();
        final id = row['id'] as String;
        _keys[id] = bundle.journalKey;
        return Book.fromMetadata(id, metadata);
      });

  /// The standalone vision board: a journal that holds one vision page and is
  /// kept off the shelf. No schema change: only a `kind` field in its
  /// encrypted metadata (SHARED_CONTRACT §4).
  Future<Book> createBoard(String userId, JournalKey master) => create(
        userId,
        master,
        const Book(id: '', title: 'Vision board', tone: 'sage', label: '', cover: null, extra: {'kind': Book.boardKind}),
      );

  Future<void> update(JournalKey master, Book book) => _guard(() async {
        final key = await journalKey(master, book.id);
        await _client.from('journals').update({
          'encrypted_metadata': await encryptJson(book.toMetadata(), key),
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        }).eq('id', book.id);
      });

  /// Atomic delete plus Storage cleanup, as on the web.
  Future<void> delete(String journalId) => _guard(() async {
        final jobId = await _client.rpc('delete_encrypted_journal_with_cleanup', params: {'p_journal_id': journalId});
        _keys.remove(journalId);
        if (jobId is String) {
          final job = await _client.from('pending_journal_asset_deletions').select('id, storage_paths').eq('id', jobId).single();
          await _runCleanup(PendingCleanup.fromRow(job));
        }
      });

  /// Deleted journals whose encrypted files are still in Storage (an earlier
  /// cleanup failed, e.g. offline). Web: listPendingAssetDeletions.
  Future<List<PendingCleanup>> pendingCleanups() => _guard(() async {
        final rows = await _client.from('pending_journal_asset_deletions').select('id, storage_paths');
        return [for (final row in rows) PendingCleanup.fromRow(row)];
      });

  /// Removes the files of one pending job, then marks it finished.
  Future<void> retryCleanup(PendingCleanup job) => _guard(() => _runCleanup(job));

  Future<void> _runCleanup(PendingCleanup job) async {
    if (job.paths.isNotEmpty) await _client.storage.from(assetBucket).remove(job.paths);
    await _client.rpc('finish_journal_asset_deletion', params: {'p_job_id': job.id});
  }

  Future<({int used, int quota})> storageUsage() => _guard(() async {
        final data = await _client.rpc('encrypted_storage_usage');
        final row = data is List ? (data.isEmpty ? null : data.first) : data;
        final map = row is Map ? row : const {};
        return (
          used: (map['used_bytes'] as num?)?.toInt() ?? 0,
          quota: (map['quota_bytes'] as num?)?.toInt() ?? 250 * 1024 * 1024,
        );
      });
}

class PendingCleanup {
  const PendingCleanup({required this.id, required this.paths});

  final String id;
  final List<String> paths;

  factory PendingCleanup.fromRow(Map<String, dynamic> row) =>
      PendingCleanup(id: row['id'].toString(), paths: List<String>.from(row['storage_paths'] as List? ?? const []));
}
