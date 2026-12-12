import 'package:blockverify/models/enums.dart';
import 'package:blockverify/models/evidence_model.dart';
import 'package:blockverify/models/shipment_event_model.dart';
import 'package:blockverify/utils/shipment_integrity_checker.dart';
import 'package:flutter_test/flutter_test.dart';

ShipmentEventModel _event({
  required EventType type,
  TxStatus status = TxStatus.confirmed,
  required DateTime timestamp,
  String? evidenceId,
}) {
  return ShipmentEventModel(
    eventId: 'evt-${type.name}-${timestamp.millisecondsSinceEpoch}',
    eventType: type,
    actorUid: 'uid-1',
    actorName: 'Test Actor',
    actorRole: UserRole.manufacturer,
    timestamp: timestamp,
    evidenceId: evidenceId,
    txHash: status == TxStatus.confirmed ? '0x${type.name}' : null,
    txStatus: status,
  );
}

EvidenceModel _evidence({
  required String evidenceId,
  required EvidenceStage stage,
  String? perceptualHash,
}) {
  return EvidenceModel(
    evidenceId: evidenceId,
    stage: stage,
    storagePath: 'shipments/BV-TEST/${stage.name}/$evidenceId.jpg',
    downloadUrl: 'https://example.com/$evidenceId.jpg',
    sha256Hash: 'a' * 64,
    perceptualHash: perceptualHash,
    capturedByUid: 'uid-1',
    capturedByName: 'Test Actor',
    timestamp: DateTime(2026, 1, 1),
  );
}

void main() {
  group('ShipmentIntegrityChecker.check — healthy shipments', () {
    test('a freshly created shipment with no events yet produces no warnings', () {
      final warnings = ShipmentIntegrityChecker.check(status: ShipmentStatus.created, events: []);
      expect(warnings, isEmpty);
    });

    test('a shipment that has progressed normally, with every required event confirmed and in order, is clean', () {
      final events = [
        _event(type: EventType.orderCreated, timestamp: DateTime(2026, 1, 1, 9)),
        _event(type: EventType.manufacturerVerified, timestamp: DateTime(2026, 1, 1, 10)),
        _event(type: EventType.shipped, timestamp: DateTime(2026, 1, 1, 11)),
        _event(type: EventType.hubReceived, timestamp: DateTime(2026, 1, 2, 9)),
        _event(type: EventType.hubVerified, timestamp: DateTime(2026, 1, 2, 10)),
      ];

      final warnings = ShipmentIntegrityChecker.check(status: ShipmentStatus.hubVerified, events: events);
      expect(warnings, isEmpty);
    });

    test('a fully completed shipment with every stage confirmed in order is clean', () {
      final events = [
        _event(type: EventType.orderCreated, timestamp: DateTime(2026, 1, 1, 9)),
        _event(type: EventType.manufacturerVerified, timestamp: DateTime(2026, 1, 1, 10)),
        _event(type: EventType.shipped, timestamp: DateTime(2026, 1, 1, 11)),
        _event(type: EventType.hubReceived, timestamp: DateTime(2026, 1, 2, 9)),
        _event(type: EventType.hubVerified, timestamp: DateTime(2026, 1, 2, 10)),
        _event(type: EventType.delivered, timestamp: DateTime(2026, 1, 3, 9)),
        _event(type: EventType.customerConfirmed, timestamp: DateTime(2026, 1, 3, 10)),
      ];

      final warnings = ShipmentIntegrityChecker.check(status: ShipmentStatus.completed, events: events);
      expect(warnings, isEmpty);
    });
  });

  group('ShipmentIntegrityChecker.check — missing required event', () {
    test('flags a shipment marked SHIPPED with no confirmed manufacturer-verified event', () {
      final warnings = ShipmentIntegrityChecker.check(
        status: ShipmentStatus.shipped,
        events: [_event(type: EventType.orderCreated, timestamp: DateTime(2026, 1, 1))],
      );

      expect(warnings, isNotEmpty);
      expect(warnings.first, contains('Manufacturer Verified'));
    });

    test('flags a shipment marked COMPLETED with no confirmed customer-confirmed event', () {
      final events = [
        _event(type: EventType.orderCreated, timestamp: DateTime(2026, 1, 1, 9)),
        _event(type: EventType.manufacturerVerified, timestamp: DateTime(2026, 1, 1, 10)),
        _event(type: EventType.shipped, timestamp: DateTime(2026, 1, 1, 11)),
        _event(type: EventType.hubVerified, timestamp: DateTime(2026, 1, 2, 10)),
        _event(type: EventType.delivered, timestamp: DateTime(2026, 1, 3, 9)),
        // No customerConfirmed event, despite status claiming COMPLETED.
      ];

      final warnings = ShipmentIntegrityChecker.check(status: ShipmentStatus.completed, events: events);

      expect(warnings.any((w) => w.contains('Customer Confirmed')), isTrue);
    });

    test('does not flag a required event for a stage the shipment has not reached yet', () {
      // Status is still CREATED, so it is fine that no manufacturerVerified
      // event exists — that check only applies once status >= shipped.
      final warnings = ShipmentIntegrityChecker.check(status: ShipmentStatus.created, events: []);
      expect(warnings, isEmpty);
    });
  });

  group('ShipmentIntegrityChecker.check — unconfirmed transactions', () {
    test('flags an event recorded as PENDING', () {
      final warnings = ShipmentIntegrityChecker.check(
        status: ShipmentStatus.created,
        events: [_event(type: EventType.orderCreated, status: TxStatus.pending, timestamp: DateTime(2026, 1, 1))],
      );

      expect(warnings.any((w) => w.contains('PENDING')), isTrue);
    });

    test('flags an event recorded as FAILED', () {
      final warnings = ShipmentIntegrityChecker.check(
        status: ShipmentStatus.created,
        events: [_event(type: EventType.orderCreated, status: TxStatus.failed, timestamp: DateTime(2026, 1, 1))],
      );

      expect(warnings.any((w) => w.contains('FAILED')), isTrue);
    });
  });

  group('ShipmentIntegrityChecker.check — chronological order', () {
    test('flags events that are confirmed out of the expected stage order', () {
      final events = [
        _event(type: EventType.orderCreated, timestamp: DateTime(2026, 1, 2)),
        // manufacturerVerified timestamped BEFORE orderCreated — impossible
        // in a healthy record, should be flagged as out of order.
        _event(type: EventType.manufacturerVerified, timestamp: DateTime(2026, 1, 1)),
      ];

      final warnings = ShipmentIntegrityChecker.check(status: ShipmentStatus.manufacturerVerified, events: events);

      expect(warnings.any((w) => w.contains('out of the expected order')), isTrue);
    });

    test('does not flag events that are in the expected order', () {
      final events = [
        _event(type: EventType.orderCreated, timestamp: DateTime(2026, 1, 1)),
        _event(type: EventType.manufacturerVerified, timestamp: DateTime(2026, 1, 2)),
      ];

      final warnings = ShipmentIntegrityChecker.check(status: ShipmentStatus.manufacturerVerified, events: events);

      expect(warnings.any((w) => w.contains('out of the expected order')), isFalse);
    });
  });

  group('ShipmentIntegrityChecker.check — visual consistency between handoff photos', () {
    test('does not flag two checkpoints whose photos have identical perceptual hashes', () {
      final events = [
        _event(
          type: EventType.manufacturerVerified,
          timestamp: DateTime(2026, 1, 1),
          evidenceId: 'ev-mfr',
        ),
        _event(
          type: EventType.hubReceived,
          timestamp: DateTime(2026, 1, 2),
          evidenceId: 'ev-hub',
        ),
      ];
      final evidence = [
        _evidence(evidenceId: 'ev-mfr', stage: EvidenceStage.manufacturer, perceptualHash: '0000000000000000'),
        _evidence(evidenceId: 'ev-hub', stage: EvidenceStage.hub, perceptualHash: '0000000000000000'),
      ];

      final warnings = ShipmentIntegrityChecker.check(
        status: ShipmentStatus.receivedAtHub,
        events: events,
        evidence: evidence,
      );

      expect(warnings, isEmpty);
    });

    test('flags a hub photo that looks nothing like the manufacturer\'s photo — the swap scenario', () {
      final events = [
        _event(
          type: EventType.manufacturerVerified,
          timestamp: DateTime(2026, 1, 1),
          evidenceId: 'ev-mfr',
        ),
        _event(
          type: EventType.hubReceived,
          timestamp: DateTime(2026, 1, 2),
          evidenceId: 'ev-hub',
        ),
      ];
      final evidence = [
        // All-zero vs all-one hashes are maximally different (64/64 bits),
        // simulating a package photographed at the hub that doesn't match
        // what the manufacturer actually shipped.
        _evidence(evidenceId: 'ev-mfr', stage: EvidenceStage.manufacturer, perceptualHash: '0000000000000000'),
        _evidence(evidenceId: 'ev-hub', stage: EvidenceStage.hub, perceptualHash: 'ffffffffffffffff'),
      ];

      final warnings = ShipmentIntegrityChecker.check(
        status: ShipmentStatus.receivedAtHub,
        events: events,
        evidence: evidence,
      );

      expect(warnings, isNotEmpty);
      expect(warnings.any((w) => w.toLowerCase().contains('visually different')), isTrue);
    });

    test('does not flag a small hash difference consistent with normal lighting/angle variation', () {
      final events = [
        _event(type: EventType.manufacturerVerified, timestamp: DateTime(2026, 1, 1), evidenceId: 'ev-mfr'),
        _event(type: EventType.hubReceived, timestamp: DateTime(2026, 1, 2), evidenceId: 'ev-hub'),
      ];
      final evidence = [
        // Differ by only 1 bit — well under the similarity threshold.
        _evidence(evidenceId: 'ev-mfr', stage: EvidenceStage.manufacturer, perceptualHash: '0000000000000000'),
        _evidence(evidenceId: 'ev-hub', stage: EvidenceStage.hub, perceptualHash: '0000000000000001'),
      ];

      final warnings = ShipmentIntegrityChecker.check(
        status: ShipmentStatus.receivedAtHub,
        events: events,
        evidence: evidence,
      );

      expect(warnings, isEmpty);
    });

    test('does not flag anything when a checkpoint has no perceptual hash on file (no false positive)', () {
      final events = [
        _event(type: EventType.manufacturerVerified, timestamp: DateTime(2026, 1, 1), evidenceId: 'ev-mfr'),
        _event(type: EventType.hubReceived, timestamp: DateTime(2026, 1, 2), evidenceId: 'ev-hub'),
      ];
      final evidence = [
        _evidence(evidenceId: 'ev-mfr', stage: EvidenceStage.manufacturer, perceptualHash: null),
        _evidence(evidenceId: 'ev-hub', stage: EvidenceStage.hub, perceptualHash: 'ffffffffffffffff'),
      ];

      final warnings = ShipmentIntegrityChecker.check(
        status: ShipmentStatus.receivedAtHub,
        events: events,
        evidence: evidence,
      );

      expect(warnings, isEmpty);
    });

    test('does not crash or warn when only one checkpoint has evidence so far', () {
      final events = [
        _event(type: EventType.manufacturerVerified, timestamp: DateTime(2026, 1, 1), evidenceId: 'ev-mfr'),
      ];
      final evidence = [
        _evidence(evidenceId: 'ev-mfr', stage: EvidenceStage.manufacturer, perceptualHash: '0000000000000000'),
      ];

      final warnings = ShipmentIntegrityChecker.check(
        status: ShipmentStatus.manufacturerVerified,
        events: events,
        evidence: evidence,
      );

      expect(warnings, isEmpty);
    });
  });
}
