/// 本地窗口是否已经覆盖服务器最后一条消息。
/// 服务器序号未知，或本地还没有序号时，不能当成已经追上。
bool localMessageWindowCoversServer({
  required int localMaxSeq,
  required int serverLastSeq,
}) {
  return localMaxSeq > 0 && serverLastSeq > 0 && localMaxSeq >= serverLastSeq;
}

/// 断线后是否还要为这个会话拉增量。
/// 服务器序号已知时，只补本地落后的部分。
/// 服务器序号未知时，只补「有未读、本地却还没有消息」的会话。
bool chatNeedsMissedMessageSync({
  required int serverLastSeq,
  required int localMaxSeq,
  required int unreadCount,
}) {
  if (serverLastSeq > 0) return localMaxSeq < serverLastSeq;
  return unreadCount > 0 && localMaxSeq == 0;
}

/// 序号已经追上时，仍要在这几种情况核对最近一页：
/// 这次进程还没核对过、断线重连之后，或撤回/编辑发生时人不在这个会话里。
bool messageWindowNeedsServerReconcile({
  required DateTime? freshAt,
  required DateTime? invalidatedAt,
}) {
  if (freshAt == null) return true;
  if (invalidatedAt == null) return false;
  return !freshAt.isAfter(invalidatedAt);
}
