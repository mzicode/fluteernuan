import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:customer/core/services/api/chat_service.dart' as api;
import 'package:customer/core/services/api/websocket_service.dart';
import 'package:customer/features/chat/providers/chat_provider.dart';
import 'package:customer/features/chat/providers/message_provider.dart';

class _FakeChatService implements api.ChatService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeWebSocketService implements WebSocketService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// 账号为空时通知器不会注册 WebSocket 处理器，也不会写本地缓存，只改动内存状态。
class _TestChatListNotifier extends ChatListNotifier {
  _TestChatListNotifier(Ref ref)
      : super(_FakeChatService(), _FakeWebSocketService(), ref, '');

  void seed(List<ChatItem> chats) {
    state = ChatListState(regularChats: chats);
  }
}

final _chatListProvider =
    StateNotifierProvider<_TestChatListNotifier, ChatListState>(
  (ref) => _TestChatListNotifier(ref),
);

ChatItem _chat({int unreadCount = 3}) => ChatItem(
      id: 'chat-1',
      name: 'Group',
      type: ChatItemType.group,
      unreadCount: unreadCount,
      hasMention: unreadCount > 0,
      createdAt: DateTime(2026, 1, 1),
    );

MessageItem _incoming(int seq, {bool revoked = false}) => MessageItem(
      id: 'msg-$seq',
      chatId: 'chat-1',
      senderId: 'user-2',
      senderName: 'User 2',
      content: 'hello',
      isOutgoing: false,
      isDeleted: revoked,
      createdAt: DateTime(2026, 1, 1),
      seq: seq,
    );

void main() {
  group('hasUnreadIncomingAfter', () {
    final read = [
      _incoming(10),
      MessageItem(
        id: 'msg-11',
        chatId: 'chat-1',
        senderId: 'user-1',
        senderName: 'Me',
        content: 'reply',
        isOutgoing: true,
        createdAt: DateTime(2026, 1, 1),
        seq: 11,
      ),
    ];

    test('treats everything up to the receipt as read', () {
      expect(hasUnreadIncomingAfter(read, 10), isFalse);
    });

    test('keeps an incoming message that arrived after the receipt unread', () {
      expect(hasUnreadIncomingAfter([...read, _incoming(12)], 10), isTrue);
    });

    test('ignores revoked and system messages the user cannot read', () {
      expect(
          hasUnreadIncomingAfter([...read, _incoming(12, revoked: true)], 10),
          isFalse);
      expect(
        hasUnreadIncomingAfter([
          ...read,
          _incoming(12).copyWith(type: MessageItemType.system),
        ], 10),
        isFalse,
      );
    });
  });

  group('ChatListNotifier.syncUnreadAfterReadReceipt', () {
    _TestChatListNotifier createChatList() {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      return container.read(_chatListProvider.notifier);
    }

    test('clears the unread badge as soon as the receipt goes out', () {
      final notifier = createChatList();
      notifier.seed([_chat()]);

      notifier.syncUnreadAfterReadReceipt(
        'chat-1',
        remainingUnread: 0,
        readThroughSeq: 10,
      );

      final chat = notifier.state.allChats.single;
      expect(chat.unreadCount, 0);
      expect(chat.hasMention, isFalse);
    });

    test('reduces the badge to messages that arrived after the receipt', () {
      final notifier = createChatList();
      notifier.seed([_chat()]);

      notifier.syncUnreadAfterReadReceipt(
        'chat-1',
        remainingUnread: 1,
        readThroughSeq: 10,
      );

      expect(notifier.state.allChats.single.unreadCount, 1);
    });

    test('opening the chat clears the badge immediately', () {
      final notifier = createChatList();
      notifier.seed([_chat(unreadCount: 4)]);

      notifier.setActiveChatId('chat-1');

      expect(notifier.state.allChats.single.unreadCount, 0);
      expect(notifier.state.allChats.single.hasMention, isFalse);
    });

    test('is a no-op for an unknown chat', () {
      final notifier = createChatList();
      notifier.seed([_chat()]);

      notifier.syncUnreadAfterReadReceipt(
        'chat-404',
        remainingUnread: 0,
        readThroughSeq: 10,
      );

      expect(notifier.state.allChats.single.unreadCount, 3);
    });
  });

  group('chatUnreadAfterServerRefresh', () {
    test('drops a stale server count after the local receipt covers it', () {
      expect(
        chatUnreadAfterServerRefresh(
          chatIsOpen: false,
          serverUnread: 8,
          serverLastSeq: 20,
          readThroughSeq: 20,
        ),
        0,
      );
    });

    test('keeps the server count when a newer message exists', () {
      expect(
        chatUnreadAfterServerRefresh(
          chatIsOpen: false,
          serverUnread: 2,
          serverLastSeq: 21,
          readThroughSeq: 20,
        ),
        2,
      );
    });

    test('clears the open chat even if the server still reports unread', () {
      expect(
        chatUnreadAfterServerRefresh(
          chatIsOpen: true,
          serverUnread: 8,
          serverLastSeq: 30,
          readThroughSeq: 0,
        ),
        0,
      );
    });
  });
}
