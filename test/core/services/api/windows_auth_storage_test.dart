import 'package:customer/core/services/api/windows_auth_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('clears only legacy Windows auth keys, including extra profiles', () {
    const keys = <String>[
      'auth_token',
      'auth_token__profile_instance_1',
      'user_id',
      'auth_user_data__profile_work',
      'remembered_username',
      'remembered_password__profile_work',
      'token_storage_migration_complete_v2',
      'windows_auth_preferences_v1',
      'chat_draft_1',
    ];

    expect(
      keys.where(isWindowsLegacyAuthPreferenceKey).toList(),
      [
        'auth_token',
        'auth_token__profile_instance_1',
        'user_id',
        'auth_user_data__profile_work',
        'remembered_username',
        'remembered_password__profile_work',
        'token_storage_migration_complete_v2',
      ],
    );
  });
}
