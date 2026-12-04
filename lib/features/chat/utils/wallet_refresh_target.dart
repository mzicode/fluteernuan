import 'dart:convert';

/// 从系统消息里取出红包编号。没有编号时返回 null，调用方不能据此刷新全部红包。
String? redPacketIdFromSystemPayload(String text) {
  return _idFromSystemPayload(
    text,
    const ['red_packet_id', 'packet_id', 'redPacketId'],
    nestedKeys: const ['red_packet', 'redPacket'],
  );
}

/// 从系统消息里取出转账编号。没有编号时返回 null。
String? transferIdFromSystemPayload(String text) {
  return _idFromSystemPayload(
    text,
    const ['transfer_id', 'transferId'],
    nestedKeys: const ['transfer'],
  );
}

String? _idFromSystemPayload(
  String text,
  List<String> keys, {
  required List<String> nestedKeys,
}) {
  final trimmed = text.trim();
  if (!trimmed.startsWith('{')) return null;
  try {
    final decoded = jsonDecode(trimmed);
    if (decoded is! Map) return null;
    return _idFromMap(
      Map<String, dynamic>.from(decoded),
      keys,
      nestedKeys,
    );
  } catch (_) {
    return null;
  }
}

String? _idFromMap(
  Map<String, dynamic> map,
  List<String> keys,
  List<String> nestedKeys,
) {
  for (final key in keys) {
    final value = _normalizedId(map[key]);
    if (value != null) return value;
  }
  for (final nested in nestedKeys) {
    final child = map[nested];
    if (child is Map) {
      final value = _normalizedId(child['id']);
      if (value != null) return value;
    }
  }
  return null;
}

String? _normalizedId(Object? raw) {
  final value = raw?.toString().trim() ?? '';
  if (value.isEmpty || value == 'null') return null;
  return value;
}
