/// Page snapshot load and checked save (web: lib/page-repository.ts).
library;

import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../crypto/journal_crypto.dart';
import 'asset_repository.dart';
import 'errors.dart';
import 'journal_page.dart';

const uploadConcurrency = 3;
const pageConcurrency = 4;
const maxPagesPerSave = 500;

class JournalSnapshot {
  JournalSnapshot(this.pages, this.revision, {this.uploadedTokens = const {}});
  final List<JournalPage> pages;
  final int revision;

  /// After a save: local pending-photo token → new asset id.
  final Map<String, String> uploadedTokens;
}

/// Reads the bytes of a photo that has not been uploaded yet.
typedef PendingPhotoReader = Future<({Uint8List bytes, String mimeType})?> Function(Map<String, dynamic> photo);

class PageRepository {
  PageRepository(this._client, this._assets);

  final SupabaseClient _client;
  final AssetRepository _assets;

  Future<JournalSnapshot> load(String journalId, JournalKey journalKey) async {
    final Object? data;
    try {
      data = await _client.rpc('load_encrypted_journal_snapshot', params: {'p_journal_id': journalId});
    } on PostgrestException catch (e) {
      throwServerError(e.message);
    }
    if (data is! Map || !validRevision(data['revision']) || data['pages'] is! List) {
      throw JournalException('The journal snapshot could not be loaded safely.');
    }
    final rows = (data['pages'] as List).cast<Map>()
      ..sort((a, b) => (a['position'] as num).compareTo(b['position'] as num));
    final pages = <JournalPage>[];
    for (final row in rows) {
      final payload = await decryptJson(Map<String, dynamic>.from(row['encrypted_payload'] as Map), journalKey);
      pages.add(JournalPage(id: row['id'] as String, data: Map<String, dynamic>.from(payload as Map)));
    }
    return JournalSnapshot(pages, data['revision'] as int);
  }

  /// Uploads new photos, then replaces the whole journal in one checked RPC.
  /// Returns the pages as saved (with asset ids and UUIDs) and the new revision.
  Future<JournalSnapshot> save({
    required String userId,
    required String journalId,
    required JournalKey journalKey,
    required List<JournalPage> pages,
    required int expectedRevision,
    required PendingPhotoReader readPending,
    void Function(int done, int total)? onAssetProgress,
  }) async {
    if (!validRevision(expectedRevision)) throw JournalSyncConflictException();
    if (pages.length > maxPagesPerSave) {
      throw JournalException('This group of pages is too large to save at once. Save fewer pages at a time.');
    }

    final pending = <({int page, int photo, Map<String, dynamic> data})>[];
    for (var p = 0; p < pages.length; p++) {
      final photos = pages[p].photos;
      for (var i = 0; i < photos.length; i++) {
        if (photos[i]['assetId'] is! String) pending.add((page: p, photo: i, data: photos[i]));
      }
    }
    var done = 0;
    if (pending.isNotEmpty) onAssetProgress?.call(0, pending.length);
    final uploaded = await mapWithConcurrency(pending, uploadConcurrency, (item, _) async {
      final source = await readPending(item.data);
      if (source == null) throw JournalException('A new photo could not be read before encryption.');
      final id = await _assets.upload(
        userId: userId,
        journalId: journalId,
        journalKey: journalKey,
        bytes: source.bytes,
        mimeType: source.mimeType,
        name: 'photo-${item.data['id']}',
      );
      onAssetProgress?.call(++done, pending.length);
      return id;
    });

    final withAssets = [
      for (var p = 0; p < pages.length; p++)
        pages[p].copyWith((data) {
          final photos = data['photos'];
          if (photos is! List) return;
          for (var k = 0; k < pending.length; k++) {
            if (pending[k].page != p) continue;
            final photo = photos[pending[k].photo] as Map;
            photo['assetId'] = uploaded[k];
            photo.remove('pendingUpload');
            photo.remove('pendingMime');
          }
        }),
    ];
    final saved = [for (final page in withAssets) page.hasValidId ? page : page.withId(const Uuid().v4())];
    final records = await mapWithConcurrency(saved, pageConcurrency, (page, position) async => {
          'id': page.id,
          'position': position,
          'encrypted_payload': await encryptJson(page.toPayload(), journalKey),
        });

    final Object? revision;
    try {
      revision = await _client.rpc('sync_encrypted_pages', params: {
        'p_journal_id': journalId,
        'p_pages': records,
        'p_expected_revision': expectedRevision,
      });
    } on PostgrestException catch (e) {
      throwServerError(e.message);
    }
    if (!validRevision(revision) || revision != expectedRevision + 1) {
      throw JournalException('The saved journal revision could not be verified. Reopen the journal before retrying.');
    }
    final tokens = <String, String>{
      for (var k = 0; k < pending.length; k++)
        if (pending[k].data['pendingUpload'] is String) pending[k].data['pendingUpload'] as String: uploaded[k],
    };
    return JournalSnapshot(saved, revision as int, uploadedTokens: tokens);
  }
}
