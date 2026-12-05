/// Encrypted photo upload and download (web: lib/asset-repository.ts).
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../crypto/journal_crypto.dart';
import 'errors.dart';
import 'journal_repository.dart';

const maxUploadAttempts = 3;

/// Retries transient failures with 250/500 ms backoff; quota errors are final.
Future<T> retryAssetOperation<T>(Future<T> Function() operation, {int attempts = maxUploadAttempts}) async {
  Object? last;
  for (var attempt = 1; attempt <= attempts; attempt++) {
    try {
      return await operation();
    } on JournalStorageLimitException {
      rethrow;
    } catch (error) {
      last = error;
      if (attempt == attempts) break;
      await Future<void>.delayed(Duration(milliseconds: 250 * (1 << (attempt - 1))));
    }
  }
  throw last!;
}

/// Runs [task] over [items] with at most [limit] in flight, keeping order.
Future<List<R>> mapWithConcurrency<T, R>(List<T> items, int limit, Future<R> Function(T item, int index) task) async {
  final results = List<R?>.filled(items.length, null);
  var next = 0;
  Future<void> worker() async {
    while (next < items.length) {
      final index = next++;
      results[index] = await task(items[index], index);
    }
  }

  await Future.wait(List.generate(limit < items.length ? limit : items.length, (_) => worker()));
  return results.cast<R>();
}

class AssetRepository {
  AssetRepository(this._client);

  final SupabaseClient _client;
  final Map<String, Uint8List> _memory = {};
  Directory? _cacheDir;

  Future<Directory> _cache() async {
    final dir = _cacheDir ??= Directory('${(await getApplicationCacheDirectory()).path}/encrypted-assets');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir;
  }

  /// Encrypts [bytes] with the journal key, uploads the ciphertext to
  /// `{userId}/{journalId}/{assetId}.bin` and records the encrypted metadata.
  Future<String> upload({
    required String userId,
    required String journalId,
    required JournalKey journalKey,
    required Uint8List bytes,
    required String mimeType,
    required String name,
  }) {
    return retryAssetOperation(() async {
      final encrypted = await encryptBinary(bytes, journalKey);
      final id = const Uuid().v4();
      final path = '$userId/$journalId/$id.bin';
      try {
        await _client.storage.from(assetBucket).uploadBinary(
              path,
              encrypted.ciphertext,
              fileOptions: const FileOptions(contentType: 'application/octet-stream', upsert: false),
            );
      } on StorageException catch (e) {
        throwServerError(e.message);
      }
      final metadata = await encryptJson({'iv': encrypted.iv, 'mimeType': mimeType, 'name': name, 'version': 1}, journalKey);
      try {
        await _client.from('encrypted_assets').insert({
          'id': id,
          'journal_id': journalId,
          'owner_id': userId,
          'storage_path': path,
          'encrypted_metadata': metadata,
        });
      } on PostgrestException catch (e) {
        await _client.storage.from(assetBucket).remove([path]).catchError((_) => <FileObject>[]);
        throwServerError(e.message);
      }
      _memory[id] = bytes;
      return id;
    });
  }

  /// Decrypted bytes of a photo. The on-disk cache holds ciphertext and the
  /// still-encrypted metadata only, never clear images.
  Future<Uint8List> load(String assetId, JournalKey journalKey) async {
    final hit = _memory[assetId];
    if (hit != null) return hit;
    final dir = await _cache();
    final cipherFile = File('${dir.path}/$assetId.bin');
    final metaFile = File('${dir.path}/$assetId.json');
    if (cipherFile.existsSync() && metaFile.existsSync()) {
      try {
        final encryptedMeta = Map<String, dynamic>.from(jsonDecode(await metaFile.readAsString()) as Map);
        final meta = await decryptJson(encryptedMeta, journalKey) as Map;
        final clear = await decryptBinary(await cipherFile.readAsBytes(), meta['iv'] as String, journalKey);
        return _memory[assetId] = clear;
      } catch (_) {
        // A broken cache entry must not block a fresh download.
        if (cipherFile.existsSync()) cipherFile.deleteSync();
        if (metaFile.existsSync()) metaFile.deleteSync();
      }
    }
    try {
      final row = await _client.from('encrypted_assets').select('id, storage_path, encrypted_metadata').eq('id', assetId).single();
      final encryptedMeta = Map<String, dynamic>.from(row['encrypted_metadata'] as Map);
      final meta = await decryptJson(encryptedMeta, journalKey) as Map;
      final downloaded = await _client.storage.from(assetBucket).download(row['storage_path'] as String);
      final clear = await decryptBinary(downloaded, meta['iv'] as String, journalKey);
      await cipherFile.writeAsBytes(downloaded, flush: true);
      await metaFile.writeAsString(jsonEncode(encryptedMeta), flush: true);
      return _memory[assetId] = clear;
    } on PostgrestException catch (e) {
      throwServerError(e.message);
    } on StorageException catch (e) {
      throwServerError(e.message);
    }
  }

  void clearMemory() => _memory.clear();

}
