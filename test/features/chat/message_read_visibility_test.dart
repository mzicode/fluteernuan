import 'dart:ui' show AppLifecycleState;

import 'package:flutter_test/flutter_test.dart';
import 'package:customer/features/chat/utils/message_read_visibility.dart';

void main() {
  group('isAppForegroundForMessageRead', () {
    test('phones only count messages read while the app is resumed', () {
      expect(
        isAppForegroundForMessageRead(
          AppLifecycleState.resumed,
          isWindows: false,
        ),
        isTrue,
      );
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        null,
      ]) {
        expect(
          isAppForegroundForMessageRead(state, isWindows: false),
          isFalse,
          reason: '$state must not count as foreground on phones',
        );
      }
    });

    test('Windows keeps reading while the window is on screen', () {
      // Windows 引擎在顶层窗口没有键盘焦点时报 inactive，首个窗口事件之前是 null。
      for (final state in [
        AppLifecycleState.resumed,
        AppLifecycleState.inactive,
        null,
      ]) {
        expect(
          isAppForegroundForMessageRead(state, isWindows: true),
          isTrue,
          reason: '$state means the window is still visible on Windows',
        );
      }
    });

    test('Windows stops reading once the window is minimized or hidden', () {
      for (final state in [
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.detached,
      ]) {
        expect(
          isAppForegroundForMessageRead(state, isWindows: true),
          isFalse,
          reason: '$state means the user cannot see the window',
        );
      }
    });
  });

  group('message read visibility', () {
    test('does not read an incoming message before it is exposed', () {
      expect(
        shouldMarkMessageAsExposed(
          isIncoming: true,
          sequence: 12,
          appIsResumed: true,
          visibleFraction: 0.1,
          itemHeight: 80,
        ),
        isFalse,
      );
    });

    test('reads a normal incoming message after half is visible', () {
      expect(
        shouldMarkMessageAsExposed(
          isIncoming: true,
          sequence: 12,
          appIsResumed: true,
          visibleFraction: 0.5,
          itemHeight: 80,
        ),
        isTrue,
      );
    });

    test('reads a tall incoming message after 48 visible pixels', () {
      expect(
        shouldMarkMessageAsExposed(
          isIncoming: true,
          sequence: 12,
          appIsResumed: true,
          visibleFraction: 0.12,
          itemHeight: 400,
        ),
        isTrue,
      );
    });

    test('never derives read state from outgoing or background rows', () {
      expect(
        shouldMarkMessageAsExposed(
          isIncoming: false,
          sequence: 12,
          appIsResumed: true,
          visibleFraction: 1,
          itemHeight: 80,
        ),
        isFalse,
      );
      expect(
        shouldMarkMessageAsExposed(
          isIncoming: true,
          sequence: 12,
          appIsResumed: false,
          visibleFraction: 1,
          itemHeight: 80,
        ),
        isFalse,
      );
    });
  });
}
