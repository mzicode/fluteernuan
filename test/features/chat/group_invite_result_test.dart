import 'package:customer/features/chat/utils/group_invite_result.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('approval response does not count the friend as joined', () {
    final outcome = parseGroupInviteOutcome({
      'added': 0,
      'pending': 1,
      'requested': 1,
      'requires_approval': true,
      'requests': [
        {
          'user_id': '00000000-0000-4000-8000-000000000001',
          'request_id': 7,
          'existing': false,
        },
      ],
      'skipped': [],
    });

    expect(outcome.requiresApproval, isTrue);
    expect(outcome.pending, 1);
    expect(outcome.requested, 1);
    expect(outcome.membersJoined, isFalse);
    expect(outcome.isPendingConfirmed, isTrue);
    expect(outcome.isNewlyPending, isTrue);
    expect(outcome.isAlreadyPending, isFalse);
  });

  test('repeat approval keeps the same pending request', () {
    final outcome = parseGroupInviteOutcome({
      'added': 0,
      'pending': 1,
      'requested': 0,
      'requires_approval': true,
      'requests': [
        {
          'user_id': '00000000-0000-4000-8000-000000000001',
          'request_id': 7,
          'existing': true,
        },
      ],
    });

    expect(outcome.pending, 1);
    expect(outcome.requested, 0);
    expect(outcome.membersJoined, isFalse);
    expect(outcome.isPendingConfirmed, isTrue);
    expect(outcome.isAlreadyPending, isTrue);
    expect(outcome.isNewlyPending, isFalse);
    expect(outcome.existingPendingCount, 1);
  });

  test('direct add uses the server added count', () {
    final outcome = parseGroupInviteOutcome({
      'added': 1,
    });

    expect(outcome.requiresApproval, isFalse);
    expect(outcome.added, 1);
    expect(outcome.membersJoined, isTrue);
  });

  test('skipped reasons stay available when nobody is added', () {
    final outcome = parseGroupInviteOutcome({
      'added': 0,
      'pending': 0,
      'requires_approval': true,
      'skipped': [
        {'user_id': 'a', 'reason': 'not_friend'},
        {'user_id': 'b', 'reason': 'capacity'},
      ],
    });

    expect(outcome.membersJoined, isFalse);
    expect(outcome.pending, 0);
    expect(outcome.skipped.map((item) => item.reason), [
      'not_friend',
      'capacity',
    ]);
  });

  test('requested count still marks approval when pending is missing', () {
    final outcome = parseGroupInviteOutcome({
      'added': 0,
      'requested': 2,
      'requires_approval': true,
    });

    expect(outcome.requiresApproval, isTrue);
    expect(outcome.requested, 2);
    expect(outcome.membersJoined, isFalse);
  });
}
