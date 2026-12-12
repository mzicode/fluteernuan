import 'package:customer/core/services/api/api_client.dart';
import 'package:customer/core/services/api/chat_service.dart' as api;
import 'package:customer/core/services/api/system_settings_service.dart';
import 'package:customer/core/services/api/websocket_service.dart';
import 'package:customer/core/services/e2ee/e2ee_models.dart';
import 'package:customer/core/services/e2ee/e2ee_service.dart';
import 'package:customer/features/chat/providers/chat_provider.dart';
import 'package:flutter_test/flutter_test.dart';

class _NoopApiClient implements ApiClient {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _NoopWebSocketService implements WebSocketService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _NoopSystemSettingsService implements SystemSettingsService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _CountingE2EEService implements E2EEService {
  int decryptCalls = 0;
  E2EEDecryptResult? nextResult;
  Duration artificialDelay;

  _CountingE2EEService({
    this.nextResult,
    this.artificialDelay = Duration.zero,
  });

  @override
  Future<E2EEDecryptResult?> decryptRawPayload(
    Map<String, dynamic> rawPayload,
  ) async {
    decryptCalls++;
    if (artificialDelay > Duration.zero) {
      await Future<void>.delayed(artificialDelay);
    }
    return nextResult;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

ChatItem _buildChat({
  required String id,
  required String name,
  int unreadCount = 0,
  bool isPinned = false,
  bool isMuted = false,
}) {
  return ChatItem(
    id: id,
    name: name,
    type: ChatItemType.group,
    unreadCount: unreadCount,
    isPinned: isPinned,
    isMuted: isMuted,
    createdAt: DateTime(2026, 1, 1),
  );
}

void main() {
  group('ChatListState O(1) derived cache', () {
    test('indexes chats, muted status, and unread totals accurately', () {
      final pinned = [
        _buildChat(
          id: 'g-pinned',
          name: 'Pinned Group',
          unreadCount: 5,
          isPinned: true,
        ),
        _buildChat(
          id: 'g-muted',
          name: 'Muted Group',
          unreadCount: 99,
          isPinned: true,
          isMuted: true,
        ),
      ];
      final regular = List.generate(
        50,
        (index) => _buildChat(
          id: 'g-$index',
          name: 'Group $index',
          unreadCount: index == 3 ? 7 : 0,
        ),
      );

      const empty = ChatListState();
      expect(empty.allChats, isEmpty);
      expect(empty.totalUnreadCount, 0);
      expect(empty.hasChat('g-0'), isFalse);

      final state = empty.copyWith(
        pinnedChats: pinned,
        regularChats: regular,
      );

      expect(state.allChats.length, 52);
      expect(identical(state.allChats, state.allChats), isTrue);
      // Preserves exact totalUnreadCount sum across pinned + regular chats (5 + 99 + 7).
      expect(state.totalUnreadCount, 111);
      expect(state.findChatById('g-pinned')?.name, 'Pinned Group');
      expect(state.findChatById('g-3')?.unreadCount, 7);
      expect(state.findChatById('missing'), isNull);
      expect(state.hasChat('g-49'), isTrue);
      expect(state.isChatMuted('g-muted'), isTrue);
      expect(state.isChatMuted('g-pinned'), isFalse);

      final updated = state.copyWith(
        regularChats: [
          for (final item in regular)
            if (item.id == 'g-3') item.copyWith(unreadCount: 0) else item,
        ],
      );
      expect(updated.totalUnreadCount, 104);
      expect(updated.findChatById('g-3')?.unreadCount, 0);
    });
  });

  group('ChatTypingNotifier throttling', () {
    test('throttles rapid group typing updates and clears immediately on stop',
        () async {
      final notifier = ChatTypingNotifier();
      addTearDown(notifier.dispose);

      final emissions = <Map<String, String>>[];
      final removeListener = notifier.addListener((state) {
        emissions.add(state);
      }, fireImmediately: false);
      addTearDown(removeListener);

      notifier.setTypingText('group-1', 'Alice 正在输入...');
      notifier.setTypingText('group-1', 'Bob 正在输入...');
      notifier.setTypingText('group-1', 'Carol 正在输入...');
      // Throttled within 300ms window: no synchronous emission storm.
      expect(emissions, isEmpty);

      await Future<void>.delayed(const Duration(milliseconds: 340));
      expect(emissions.length, 1);
      expect(notifier.state['group-1'], 'Carol 正在输入...');

      // Clearing chat immediately removes typing text without waiting 300ms.
      notifier.clearChatImmediately('group-1');
      expect(notifier.state.containsKey('group-1'), isFalse);
      expect(emissions.length, 2);
    });
  });

  group('ChatService E2EE incoming message deduplication', () {
    Map<String, dynamic> encryptedMessageJson({
      String id = 'm-1',
      String ciphertext = 'cipher-abc',
      String mac = 'mac-xyz',
    }) {
      return <String, dynamic>{
        'id': id,
        'chat_id': 'group-big',
        'sender_id': 'u-sender',
        'type': 1,
        'content': <String, dynamic>{'text': '[encrypted]'},
        'seq': 101,
        'created_at': '2026-12-06T10:00:00Z',
        'e2ee': <String, dynamic>{
          'version': 1,
          'algo': 'rsa-oaep-2048+aes-256-cbc+hmac-sha256',
          'iv': 'aXY=',
          'ciphertext': ciphertext,
          'mac': mac,
          'envelopes': List.generate(
            500,
            (i) => <String, dynamic>{
              'user_id': 'u-$i',
              'device_id': 'dev-$i',
              'algo': 'rsa-jwk-oaep-2048',
              'encrypted_key': 'key-$i',
            },
          ),
        },
      };
    }

    test(
        'deduplicates concurrent and subsequent decryptions for identical payload',
        () async {
      final fakeE2EE = _CountingE2EEService(
        nextResult: const E2EEDecryptResult(
          content: <String, dynamic>{
            'text': 'Decrypted hello from 500-member group!',
          },
          mentions: <String>['u-42'],
        ),
        artificialDelay: const Duration(milliseconds: 30),
      );
      final chatService = api.ChatService(
        _NoopApiClient(),
        _NoopWebSocketService(),
        fakeE2EE,
        _NoopSystemSettingsService(),
      );

      final raw = encryptedMessageJson();
      // Simulate ChatListNotifier and MessageListNotifier parsing the same WS frame concurrently.
      final results = await Future.wait([
        chatService.parseIncomingMessage(raw),
        chatService.parseIncomingMessage(raw),
      ]);

      expect(fakeE2EE.decryptCalls, 1);
      expect(
        results[0].content.text,
        'Decrypted hello from 500-member group!',
      );
      expect(
        results[1].content.text,
        'Decrypted hello from 500-member group!',
      );
      expect(results[0].mentions, const <String>['u-42']);

      // Subsequent sync/reconcile parse hits LRU cache without re-decrypting.
      final cachedMsg = await chatService.parseIncomingMessage(raw);
      expect(fakeE2EE.decryptCalls, 1);
      expect(
        cachedMsg.content.text,
        'Decrypted hello from 500-member group!',
      );
    });

    test('does not cache failed decryptions so key recovery can retry',
        () async {
      final fakeE2EE = _CountingE2EEService(nextResult: null);
      final chatService = api.ChatService(
        _NoopApiClient(),
        _NoopWebSocketService(),
        fakeE2EE,
        _NoopSystemSettingsService(),
      );

      final raw = encryptedMessageJson(
        id: 'm-recover',
        ciphertext: 'cipher-recover',
        mac: 'mac-recover',
      );
      final firstAttempt = await chatService.parseIncomingMessage(raw);
      expect(
        firstAttempt.content.text,
        isNot('Recovered group message!'),
      );
      expect(fakeE2EE.decryptCalls, 1);

      // Simulate recovery key import succeeding afterwards.
      fakeE2EE.nextResult = const E2EEDecryptResult(
        content: <String, dynamic>{'text': 'Recovered group message!'},
      );
      final secondAttempt = await chatService.parseIncomingMessage(raw);
      expect(secondAttempt.content.text, 'Recovered group message!');
      expect(fakeE2EE.decryptCalls, 2);
    });
  });

  group('large group realtime limits', () {
    ChatItem chat({
      required String id,
      ChatItemType type = ChatItemType.group,
      int realMemberCount = 0,
    }) {
      return ChatItem(
        id: id,
        name: id,
        type: type,
        realMemberCount: realMemberCount,
        createdAt: DateTime(2026, 1, 1),
      );
    }

    test('only groups and channels above 500 skip crowd realtime', () {
      expect(
        isLargeGroupRealtimeChat(chat(id: 'g', realMemberCount: 500)),
        isFalse,
      );
      expect(
        isLargeGroupRealtimeChat(chat(id: 'g', realMemberCount: 501)),
        isTrue,
      );
      expect(
        isLargeGroupRealtimeChat(
          chat(
            id: 'c',
            type: ChatItemType.channel,
            realMemberCount: 800,
          ),
        ),
        isTrue,
      );
      expect(
        isLargeGroupRealtimeChat(
          chat(
            id: 'p',
            type: ChatItemType.private,
            realMemberCount: 900,
          ),
        ),
        isFalse,
      );
    });

    test('list subscription keeps the open oversized chat', () {
      final chats = [
        chat(id: 'small', realMemberCount: 20),
        chat(id: 'big', realMemberCount: 501),
        chat(id: 'open', realMemberCount: 2000),
      ];

      final idle = planChatListSubscriptions(chats);
      expect(idle.subscribe.map((item) => item.id), ['small']);
      expect(idle.unsubscribeIds, ['big', 'open']);

      final viewing = planChatListSubscriptions(chats, activeChatId: 'open');
      expect(viewing.subscribe.map((item) => item.id), ['small', 'open']);
      expect(viewing.unsubscribeIds, ['big']);
    });

    test('list refresh keeps a member count learned from chat detail', () {
      final local = chat(id: 'big', realMemberCount: 800);
      final server = chat(id: 'big', realMemberCount: 0);
      final merged = mergeServerChatsWithLocalDrafts([server], [local]);
      expect(merged.single.memberCount, 800);
    });
  });
}
