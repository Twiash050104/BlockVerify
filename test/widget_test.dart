// Pumping the real app (BlockVerifyApp) requires a live Firebase App, which
// needs mocking infrastructure this college prototype doesn't set up. This
// smoke test instead checks the enum <-> Firestore string round-trip, which
// every model and Cloud Function payload depends on being exactly right.

import 'package:flutter_test/flutter_test.dart';

import 'package:blockverify/models/enums.dart';

void main() {
  test('ShipmentStatus round-trips through its storage string', () {
    for (final status in ShipmentStatus.values) {
      expect(ShipmentStatusX.fromStorage(status.storageValue), status);
    }
  });

  test('EventType round-trips through its storage string', () {
    for (final type in EventType.values) {
      expect(EventTypeX.fromStorage(type.storageValue), type);
    }
  });

  test('IssueStatus round-trips through its storage string', () {
    for (final status in IssueStatus.values) {
      expect(IssueStatusX.fromStorage(status.storageValue), status);
    }
  });

  test('IssueOriginStage maps 1:1 from UserRole', () {
    expect(
      IssueOriginStageX.fromUserRole(UserRole.manufacturer),
      IssueOriginStage.manufacturer,
    );
    expect(IssueOriginStageX.fromUserRole(UserRole.hub), IssueOriginStage.hub);
    expect(
      IssueOriginStageX.fromUserRole(UserRole.customer),
      IssueOriginStage.customer,
    );
  });
}
