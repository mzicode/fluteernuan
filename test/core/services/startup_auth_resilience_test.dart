import 'dart:io';

import 'package:customer/bootstrap/bootstrap_native.dart';
import 'package:customer/core/services/api/api_client.dart';
import 'package:customer/core/services/api/auth_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('repairCorruptedPreferencesFileInDir', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('nuanlin_prefs_repair_');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('keeps valid JSON map intact', () async {
      final file = File(
        '${tempDir.path}${Platform.pathSeparator}shared_preferences.json',
      );
      await file.writeAsString('{"flutter.auth_token":"abc"}');

      final repaired = await repairCorruptedPreferencesFileInDir(tempDir.path);
      expect(repaired, isFalse);
      expect(await file.exists(), isTrue);
    });

    test('deletes truncated or corrupted JSON file so startup self-heals',
        () async {
      final file = File(
        '${tempDir.path}${Platform.pathSeparator}shared_preferences.json',
      );
      await file.writeAsString('{"flutter.auth_token":"trun');

      final repaired = await repairCorruptedPreferencesFileInDir(tempDir.path);
      expect(repaired, isTrue);
      expect(await file.exists(), isFalse);
    });

    test('deletes empty or non-map JSON file', () async {
      final file = File(
        '${tempDir.path}${Platform.pathSeparator}shared_preferences.json',
      );
      await file.writeAsString('   ');
      expect(await repairCorruptedPreferencesFileInDir(tempDir.path), isTrue);
      expect(await file.exists(), isFalse);

      await file.writeAsString('[1, 2, 3]');
      expect(await repairCorruptedPreferencesFileInDir(tempDir.path), isTrue);
      expect(await file.exists(), isFalse);
    });
  });

  group('isDefinitiveAuthRejection', () {
    test('returns true only for explicit 401 or 1004 rejections', () {
      expect(
        isDefinitiveAuthRejection(
          ApiResponse(code: 401, message: 'Unauthorized', httpStatus: 401),
        ),
        isTrue,
      );
      expect(
        isDefinitiveAuthRejection(
          ApiResponse(code: 1004, message: 'Device kicked', httpStatus: 200),
        ),
        isTrue,
      );
      expect(
        isDefinitiveAuthRejection(
          ApiResponse(code: 400, message: 'Token invalid', httpStatus: 401),
        ),
        isTrue,
      );
    });

    test('returns false for 5xx, 429, timeout, and network errors', () {
      for (final resp in [
        ApiResponse(code: -1, message: 'Network error'),
        ApiResponse(code: 500, message: 'Server error', httpStatus: 500),
        ApiResponse(code: 502, message: 'Bad Gateway', httpStatus: 502),
        ApiResponse(code: 503, message: 'Unavailable', httpStatus: 503),
        ApiResponse(code: 504, message: 'Timeout', httpStatus: 504),
        ApiResponse(code: 429, message: 'Too Many Requests', httpStatus: 429),
        ApiResponse(code: 408, message: 'Request Timeout', httpStatus: 408),
      ]) {
        expect(
          isDefinitiveAuthRejection(resp),
          isFalse,
          reason: 'code=${resp.code} status=${resp.httpStatus} must not logout',
        );
      }
    });
  });
}
