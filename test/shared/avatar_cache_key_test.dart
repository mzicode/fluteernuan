import 'package:flutter_test/flutter_test.dart';
import 'package:customer/shared/widgets/avatar_cache_key.dart';

void main() {
  test('avatar cache key ignores signature and fragment', () {
    expect(
      stableAvatarCacheKey(
        'https://cdn.example.com/avatar/a.png?x-amz-signature=abc&Expires=1#part',
      ),
      'https://cdn.example.com/avatar/a.png',
    );
    expect(
      stableAvatarCacheKey('https://cdn.example.com/avatar/a.png'),
      'https://cdn.example.com/avatar/a.png',
    );
    expect(stableAvatarCacheKey('not a url'), 'not a url');
  });
}
