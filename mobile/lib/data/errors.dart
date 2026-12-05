/// Error types and server error mapping shared with the web
/// (lib/page-repository.ts, lib/storage-errors.ts, lib/sync-conflict.ts).
library;

const syncConflictMessage =
    'This journal changed on another device or tab. Your draft is safe here. '
    'Save it as a separate journal to keep both versions.';
const storageFullMessage =
    'Your encrypted storage is full (250 MB). Remove unused journals or reduce page content before adding more images.';
const pageTooLargeMessage = 'This page is too large to save. Move some content to another page and try again.';

class JournalSyncConflictException implements Exception {
  @override
  String toString() => syncConflictMessage;
}

class JournalStorageLimitException implements Exception {
  JournalStorageLimitException([this.message = storageFullMessage]);
  final String message;
  @override
  String toString() => message;
}

class JournalException implements Exception {
  JournalException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Throws the same user-facing error the web would for a server message.
Never throwServerError(String message) {
  if (message.contains('encrypted_storage_quota_exceeded')) throw JournalStorageLimitException();
  if (message.contains('encrypted_page_too_large') || message.contains('page_payload_too_large')) {
    throw JournalStorageLimitException(pageTooLargeMessage);
  }
  if (message.contains('encrypted_asset_too_large')) {
    throw JournalStorageLimitException('This photo is still larger than 2 MB after compression. Choose a smaller image.');
  }
  if (message.contains('page_batch_too_large')) {
    throw JournalException('This group of pages is too large to save at once. Save fewer pages at a time.');
  }
  if (message.contains('journal_revision_conflict')) throw JournalSyncConflictException();
  throw JournalException(message);
}

bool validRevision(Object? value) => value is int && value >= 0;
