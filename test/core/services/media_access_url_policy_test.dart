import 'package:flutter_test/flutter_test.dart';
import 'package:customer/core/services/s3_direct_upload_service.dart';

void main() {
  test('treats null expires_at as a non-expiring fixed access URL', () {
    final now = DateTime.utc(2026, 12, 7, 12);
    expect(parseMediaAccessExpiresAt(null, fallbackNow: now), isNull);
    expect(isMediaAccessCacheFresh(expiresAt: null, now: now), isTrue);
  });

  test('keeps an 8-minute fallback only for unparseable expiry values', () {
    final now = DateTime.utc(2026, 12, 7, 12);
    expect(
      parseMediaAccessExpiresAt('not-a-date', fallbackNow: now),
      now.add(const Duration(minutes: 8)),
    );
    final expires = now.add(const Duration(minutes: 10));
    expect(
      parseMediaAccessExpiresAt(expires.toIso8601String(), fallbackNow: now),
      expires.toLocal(),
    );
    expect(
      isMediaAccessCacheFresh(
        expiresAt: now.add(const Duration(seconds: 10)),
        now: now,
      ),
      isFalse,
    );
  });

  test('defers unsigned CDN/S3 payloads but allows fixed same-origin access URLs', () {
    expect(
      shouldDeferUnsignedPrivateMediaUrl(
        mediaId: 'm1',
        normalizedUrl: 'https://bucket.s3.amazonaws.com/path/object.jpg',
      ),
      isTrue,
    );
    expect(
      shouldDeferUnsignedPrivateMediaUrl(
        mediaId: 'm1',
        normalizedUrl:
            'https://d45wtpn3fz3we.cloudfront.net/uploads/images/object.png',
      ),
      isTrue,
    );
    expect(
      shouldDeferUnsignedPrivateMediaUrl(
        mediaId: 'm1',
        normalizedUrl:
            'https://bucket.s3.amazonaws.com/path/object.jpg?X-Amz-Signature=abc',
      ),
      isFalse,
    );
    expect(
      isFixedSameOriginMediaAccessUrl(
        'https://web.cybndo.com/api/v1/media/file/m1.jpg?x=1',
      ),
      isTrue,
    );
    expect(
      shouldDeferUnsignedPrivateMediaUrl(
        mediaId: 'm1',
        normalizedUrl: 'https://web.cybndo.com/api/v1/media/file/m1.jpg?x=1',
      ),
      isFalse,
    );
  });

  test('skips access refresh when the message already has a fixed URL', () {
    expect(
      mediaIdsNeedingAccessRefresh(
        mediaId: 'fixed-image',
        mediaUrl: 'https://web.cybndo.com/api/v1/media/file/fixed-image.jpg',
        thumbnailMediaId: 'fixed-thumb',
        thumbnailUrl:
            'https://web.cybndo.com/api/v1/media/file/fixed-thumb.jpg',
      ),
      isEmpty,
    );
    expect(
      mediaIdsNeedingAccessRefresh(
        mediaId: 'private-image',
        mediaUrl: 'https://bucket.s3.amazonaws.com/object.jpg',
        thumbnailMediaId: 'fixed-thumb',
        thumbnailUrl:
            'https://web.cybndo.com/api/v1/media/file/fixed-thumb.jpg',
      ),
      {'private-image'},
    );
    expect(
      mediaIdsNeedingAccessRefresh(
        mediaId: 'pending-image',
        mediaUrl: null,
        thumbnailMediaId: null,
        thumbnailUrl: null,
      ),
      {'pending-image'},
    );
    expect(
      mediaIdsNeedingAccessRefresh(
        mediaId: 'same-image',
        mediaUrl: 'https://web.cybndo.com/api/v1/media/file/same-image.jpg',
        thumbnailMediaId: 'same-image',
        thumbnailUrl: null,
      ),
      isEmpty,
    );
    expect(
      mediaIdsNeedingAccessRefresh(
        mediaId: 'original',
        mediaUrl: 'https://bucket.s3.amazonaws.com/original.jpg',
        thumbnailMediaId: 'poster',
        thumbnailUrl: 'https://web.cybndo.com/api/v1/media/file/poster.jpg',
      ),
      {'original'},
    );
    expect(
      mediaIdsNeedingAccessRefresh(
        mediaId: 'signed-image',
        mediaUrl:
            'https://bucket.s3.amazonaws.com/object.jpg?X-Amz-Signature=abc',
        thumbnailMediaId: null,
        thumbnailUrl: null,
      ),
      isEmpty,
    );
  });
}
