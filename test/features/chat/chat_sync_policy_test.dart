import 'package:flutter_test/flutter_test.dart';
import 'package:customer/features/chat/utils/chat_sync_policy.dart';
import 'package:customer/features/chat/utils/wallet_refresh_target.dart';

void main() {
  test('local window covers server only when both sequences are known', () {
    expect(
      localMessageWindowCoversServer(localMaxSeq: 20, serverLastSeq: 20),
      isTrue,
    );
    expect(
      localMessageWindowCoversServer(localMaxSeq: 21, serverLastSeq: 20),
      isTrue,
    );
    expect(
      localMessageWindowCoversServer(localMaxSeq: 19, serverLastSeq: 20),
      isFalse,
    );
    expect(
      localMessageWindowCoversServer(localMaxSeq: 0, serverLastSeq: 20),
      isFalse,
    );
    expect(
      localMessageWindowCoversServer(localMaxSeq: 20, serverLastSeq: 0),
      isFalse,
    );
  });

  test('missed sync only requests chats that are actually behind', () {
    expect(
      chatNeedsMissedMessageSync(
        serverLastSeq: 20,
        localMaxSeq: 20,
        unreadCount: 0,
      ),
      isFalse,
    );
    expect(
      chatNeedsMissedMessageSync(
        serverLastSeq: 20,
        localMaxSeq: 18,
        unreadCount: 0,
      ),
      isTrue,
    );
    expect(
      chatNeedsMissedMessageSync(
        serverLastSeq: 0,
        localMaxSeq: 0,
        unreadCount: 0,
      ),
      isFalse,
    );
    expect(
      chatNeedsMissedMessageSync(
        serverLastSeq: 0,
        localMaxSeq: 0,
        unreadCount: 2,
      ),
      isTrue,
    );
    expect(
      chatNeedsMissedMessageSync(
        serverLastSeq: 0,
        localMaxSeq: 4,
        unreadCount: 2,
      ),
      isFalse,
    );
  });

  test('caught-up window is reconciled again after reconnect or a missed edit', () {
    final reconciledAt = DateTime.utc(2026, 12, 2, 12);
    expect(
      messageWindowNeedsServerReconcile(freshAt: null, invalidatedAt: null),
      isTrue,
    );
    expect(
      messageWindowNeedsServerReconcile(
        freshAt: reconciledAt,
        invalidatedAt: null,
      ),
      isFalse,
    );
    expect(
      messageWindowNeedsServerReconcile(
        freshAt: reconciledAt,
        invalidatedAt: reconciledAt.add(const Duration(seconds: 1)),
      ),
      isTrue,
    );
    expect(
      messageWindowNeedsServerReconcile(
        freshAt: reconciledAt.add(const Duration(seconds: 1)),
        invalidatedAt: reconciledAt,
      ),
      isFalse,
    );
  });

  test('wallet events refresh one id and never invent one', () {
    expect(
      redPacketIdFromSystemPayload(
        '{"type":"red_packet_claimed","red_packet_id":"rp-1"}',
      ),
      'rp-1',
    );
    expect(
      redPacketIdFromSystemPayload('{"red_packet":{"id":"rp-2"}}'),
      'rp-2',
    );
    expect(redPacketIdFromSystemPayload('领取了红包'), isNull);
    expect(
      transferIdFromSystemPayload('{"transfer":{"id":"tf-9"}}'),
      'tf-9',
    );
    expect(transferIdFromSystemPayload('{"red_packet_id":"rp-1"}'), isNull);
  });
}
