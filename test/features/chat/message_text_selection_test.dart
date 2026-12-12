import 'package:customer/features/chat/providers/message_provider.dart';
import 'package:customer/features/chat/widgets/message_bubble.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('partial text wins over the full message when copying', () {
    expect(
      preferredMessageCopyText(fullText: '全部文字', partialText: '全部'),
      '全部',
    );
    expect(
      preferredMessageCopyText(fullText: '全部文字', partialText: null),
      '全部文字',
    );
    expect(
      preferredMessageCopyText(fullText: '全部文字', partialText: ''),
      '全部文字',
    );
  });

  test('highlight clear is only kept for the menu opened by that click', () {
    final selected = rememberPartialMessageCopy(
      messageId: null,
      text: null,
      menuMessageId: null,
      menuText: null,
      nextMessageId: 'm1',
      nextText: '其中一段',
    );
    final cleared = rememberPartialMessageCopy(
      messageId: selected.messageId,
      text: selected.text,
      menuMessageId: selected.menuMessageId,
      menuText: selected.menuText,
      nextMessageId: 'm1',
      nextText: null,
    );
    expect(cleared.text, isNull);
    expect(cleared.menuText, '其中一段');
    expect(cleared.scheduleMenuExpiry, isTrue);
    expect(
      preferredMessageCopyText(
        fullText: '其中一段完整消息',
        partialText: cleared.menuMessageId == 'm1' ? cleared.menuText : null,
      ),
      '其中一段',
    );
    expect(
      preferredMessageCopyText(fullText: '其中一段完整消息', partialText: null),
      '其中一段完整消息',
    );
  });

  testWidgets('mouse drag selects part of a desktop text message', (
    tester,
  ) async {
    const content = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    String? selected;
    var rightClicks = 0;
    var longPresses = 0;
    var doubleTaps = 0;
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    await tester.binding.setSurfaceSize(const Size(900, 400));
    addTearDown(() async {
      debugDefaultTargetPlatformOverride = null;
      await tester.binding.setSurfaceSize(null);
    });

    try {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: Align(
                alignment: Alignment.topLeft,
                child: MessageBubble(
                  message: MessageItem(
                    id: 'select-message',
                    chatId: 'chat-1',
                    senderId: 'user-2',
                    senderName: 'User 2',
                    type: MessageItemType.text,
                    content: content,
                    isOutgoing: false,
                    createdAt: DateTime(2026, 12, 12, 15),
                    seq: 1,
                  ),
                  onPartialTextSelected: (value) => selected = value,
                  onSecondaryTapDown: (_) => rightClicks++,
                  onLongPressStart: (_) => longPresses++,
                  onDoubleTap: () => doubleTaps++,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      final rect = tester.getRect(find.text(content));
      final gesture = await tester.startGesture(
        rect.centerLeft + const Offset(2, 0),
        kind: PointerDeviceKind.mouse,
      );
      addTearDown(gesture.removePointer);
      await gesture.moveTo(rect.centerLeft + const Offset(90, 0));
      await tester.pump();
      await gesture.up();
      await tester.pump();

      expect(selected, isNotNull);
      expect(content.contains(selected!), isTrue);
      expect(selected!.length, greaterThan(0));
      expect(selected!.length, lessThan(content.length));
      expect(longPresses, 0);
      expect(doubleTaps, 0);

      await tester.tapAt(
        rect.center,
        buttons: kSecondaryMouseButton,
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump();
      expect(rightClicks, 1);
      await tester.pump(const Duration(milliseconds: 400));
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('mouse drag still selects a message that contains a link', (
    tester,
  ) async {
    const content = '请打开 https://example.com/docs 再看后面的说明';
    String? selected;
    await tester.binding.setSurfaceSize(const Size(900, 400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: MessageBubble(
              message: MessageItem(
                id: 'link-message',
                chatId: 'chat-1',
                senderId: 'user-2',
                senderName: 'User 2',
                type: MessageItemType.text,
                content: content,
                isOutgoing: false,
                createdAt: DateTime(2026, 12, 12, 15),
                seq: 2,
              ),
              onPartialTextSelected: (value) => selected = value,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final rect = tester.getRect(find.textContaining('请打开'));
    final gesture = await tester.startGesture(
      rect.centerLeft + const Offset(2, 0),
      kind: PointerDeviceKind.mouse,
    );
    addTearDown(gesture.removePointer);
    await gesture.moveTo(rect.centerLeft + const Offset(48, 0));
    await tester.pump();
    await gesture.up();
    await tester.pump();

    expect(selected, isNotNull);
    expect(selected!.isNotEmpty, isTrue);
  });

  testWidgets('mouse drag selects the quoted reply text', (tester) async {
    const quote = '这是被引用的一段原话';
    String? selected;
    var jumps = 0;
    await tester.binding.setSurfaceSize(const Size(900, 400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: MessageBubble(
              message: MessageItem(
                id: 'reply-message',
                chatId: 'chat-1',
                senderId: 'user-2',
                senderName: 'User 2',
                type: MessageItemType.text,
                content: '后面的回复',
                isOutgoing: false,
                createdAt: DateTime(2026, 12, 12, 15),
                seq: 3,
                replyTo: const ReplyInfo(
                  messageId: 'origin',
                  senderName: '甲',
                  content: quote,
                ),
              ),
              onPartialTextSelected: (value) => selected = value,
              onReplyTap: () => jumps++,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final rect = tester.getRect(find.text(quote));
    final gesture = await tester.startGesture(
      rect.centerLeft + const Offset(4, 0),
      kind: PointerDeviceKind.mouse,
    );
    addTearDown(gesture.removePointer);
    await gesture.moveTo(rect.center);
    await tester.pump();
    await gesture.up();
    await tester.pump();

    expect(selected, isNotNull);
    expect(quote.contains(selected!) || selected!.contains('被引用'), isTrue);
    expect(jumps, 0);

    await tester.tap(find.text(quote));
    await tester.pump();
    expect(jumps, 1);
  });
}
