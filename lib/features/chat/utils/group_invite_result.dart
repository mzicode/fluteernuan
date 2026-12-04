/// 群邀请提交结果。开关打开时服务端返回待审，关闭时按实际新增人数直加。
class GroupInviteOutcome {
  const GroupInviteOutcome({
    required this.requiresApproval,
    required this.added,
    required this.pending,
    required this.requested,
    required this.skipped,
    required this.existingPendingCount,
  });

  final bool requiresApproval;
  final int added;
  final int pending;
  final int requested;
  final List<GroupInviteSkip> skipped;
  final int existingPendingCount;

  /// 只有服务端确认新增的成员才算入群。待审不能算进群人数。
  bool get membersJoined => added > 0 && !requiresApproval;

  /// 后端确认本次邀请进入待审名单（含重复邀请仍在待审）。
  bool get isPendingConfirmed =>
      requiresApproval && (pending > 0 || requested > 0);

  /// 后端确认这些人本来就在待审名单，没有新建申请。
  bool get isAlreadyPending =>
      isPendingConfirmed &&
      requested == 0 &&
      (existingPendingCount > 0 || pending > 0);

  /// 后端确认本次新建了待审申请。
  bool get isNewlyPending => isPendingConfirmed && requested > 0;
}

class GroupInviteSkip {
  const GroupInviteSkip({required this.userId, required this.reason});

  final String userId;
  final String reason;
}

GroupInviteOutcome parseGroupInviteOutcome(Object? data) {
  if (data is! Map) {
    return const GroupInviteOutcome(
      requiresApproval: false,
      added: 0,
      pending: 0,
      requested: 0,
      skipped: [],
      existingPendingCount: 0,
    );
  }
  final map = Map<String, dynamic>.from(data);
  final skippedRaw = map['skipped'];
  final skipped = <GroupInviteSkip>[];
  if (skippedRaw is List) {
    for (final item in skippedRaw) {
      if (item is! Map) continue;
      final row = Map<String, dynamic>.from(item);
      final reason = (row['reason'] ?? '').toString().trim();
      if (reason.isEmpty) continue;
      skipped.add(
        GroupInviteSkip(
          userId: (row['user_id'] ?? '').toString(),
          reason: reason,
        ),
      );
    }
  }
  final requestsRaw = map['requests'];
  var existingPendingCount = 0;
  if (requestsRaw is List) {
    for (final item in requestsRaw) {
      if (item is! Map) continue;
      final row = Map<String, dynamic>.from(item);
      if (row['existing'] == true) existingPendingCount++;
    }
  }
  return GroupInviteOutcome(
    requiresApproval: map['requires_approval'] == true,
    added: _intValue(map['added']),
    pending: _intValue(map['pending']),
    requested: _intValue(map['requested']),
    skipped: skipped,
    existingPendingCount: existingPendingCount,
  );
}

int _intValue(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? 0;
}
