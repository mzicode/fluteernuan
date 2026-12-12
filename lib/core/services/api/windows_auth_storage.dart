export 'windows_legacy_secure_file_stub.dart'
    if (dart.library.io) 'windows_legacy_secure_file_io.dart'
    show deleteWindowsLegacySecureFile;

const String windowsAuthPreferencesFlag = 'windows_auth_preferences_v1';

const List<String> windowsLegacyAuthKeyBases = <String>[
  'auth_token',
  'user_id',
  'auth_user_data',
  'remembered_username',
  'remembered_password',
  'token_storage_migration_complete_v2',
];

bool isWindowsLegacyAuthPreferenceKey(String key) {
  for (final base in windowsLegacyAuthKeyBases) {
    if (key == base || key.startsWith('${base}__profile_')) return true;
  }
  return false;
}
