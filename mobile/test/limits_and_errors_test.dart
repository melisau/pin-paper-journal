import 'package:flutter_test/flutter_test.dart';
import 'package:pin_paper/data/asset_repository.dart';
import 'package:pin_paper/data/errors.dart';
import 'package:pin_paper/data/image_processing.dart';

void main() {
  test('containSize matches the web rule', () {
    expect(containSize(4000, 3000, 1600), (width: 1600, height: 1200));
    expect(containSize(800, 600, 1600), (width: 800, height: 600));
    expect(() => containSize(0, 10, 1600), throwsArgumentError);
  });

  test('photo limits: 10 MB source, 2 MB compressed', () {
    expect(() => checkSourceSize(10 * 1024 * 1024), returnsNormally);
    expect(() => checkSourceSize(10 * 1024 * 1024 + 1), throwsA(isA<JournalException>()));
    expect(() => checkCompressedSize(2 * 1024 * 1024), returnsNormally);
    expect(() => checkCompressedSize(2 * 1024 * 1024 + 1), throwsA(isA<JournalStorageLimitException>()));
  });

  test('server errors map to the same messages as the web', () {
    expect(() => throwServerError('journal_revision_conflict'), throwsA(isA<JournalSyncConflictException>()));
    expect(
      () => throwServerError('encrypted_storage_quota_exceeded'),
      throwsA(isA<JournalStorageLimitException>().having((e) => e.message, 'message', storageFullMessage)),
    );
    expect(
      () => throwServerError('page_payload_too_large'),
      throwsA(isA<JournalStorageLimitException>().having((e) => e.message, 'message', pageTooLargeMessage)),
    );
    expect(() => throwServerError('page_batch_too_large'), throwsA(isA<JournalException>()));
    expect(validRevision(0), isTrue);
    expect(validRevision(-1), isFalse);
    expect(validRevision('1'), isFalse);
  });

  test('mapWithConcurrency keeps order and respects the limit', () async {
    var running = 0, peak = 0;
    final out = await mapWithConcurrency(List.generate(10, (i) => i), 3, (n, _) async {
      running++;
      peak = running > peak ? running : peak;
      await Future<void>.delayed(Duration(milliseconds: 5 * (10 - n)));
      running--;
      return n * 2;
    });
    expect(out, List.generate(10, (i) => i * 2));
    expect(peak, 3);
  });

  test('retryAssetOperation retries three times but never a quota error', () async {
    var calls = 0;
    await expectLater(retryAssetOperation(() async {
      calls++;
      throw StateError('network');
    }), throwsStateError);
    expect(calls, 3);
    calls = 0;
    await expectLater(retryAssetOperation(() async {
      calls++;
      throw JournalStorageLimitException();
    }), throwsA(isA<JournalStorageLimitException>()));
    expect(calls, 1);
  });
}
