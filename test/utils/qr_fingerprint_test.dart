import 'package:blockverify/models/enums.dart';
import 'package:blockverify/models/shipment_event_model.dart';
import 'package:blockverify/utils/qr_fingerprint.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('QrFingerprint.encode/decode', () {
    test('round-trips shipmentId and status through encode then decode', () {
      final encoded = QrFingerprint.encode(
        shipmentId: 'BV-2026-000011',
        status: ShipmentStatus.outForDelivery,
        latestConfirmedTxHash: '0xabc123deadbeef',
      );

      final decoded = QrFingerprint.decode(encoded);

      expect(decoded, isNotNull);
      expect(decoded!.shipmentId, 'BV-2026-000011');
      expect(decoded.status, ShipmentStatus.outForDelivery);
    });

    test('decode returns null for a legacy bare shipment ID (pre-fingerprint QR)', () {
      // Old shipments may still have a QR printed before this feature
      // existed, encoding just the raw ID with no "BV1|" prefix. Scanning
      // one of those must fall back gracefully, not throw or misparse.
      expect(QrFingerprint.decode('BV-2026-000011'), isNull);
    });

    test('decode returns null for garbage input', () {
      expect(QrFingerprint.decode(''), isNull);
      expect(QrFingerprint.decode('not a qr payload'), isNull);
      expect(QrFingerprint.decode('BV1|only|three|parts|extra'), isNull);
    });

    test('decode returns null when the embedded status is not a real ShipmentStatus', () {
      expect(QrFingerprint.decode('BV1|BV-2026-000011|NOT_A_REAL_STATUS|abc123'), isNull);
    });
  });

  group('QrFingerprint.recompute', () {
    test('matches the encoded fingerprint when nothing about the shipment has changed', () {
      const shipmentId = 'BV-2026-000011';
      const status = ShipmentStatus.outForDelivery;
      const txHash = '0xabc123deadbeef';

      final encoded = QrFingerprint.encode(
        shipmentId: shipmentId,
        status: status,
        latestConfirmedTxHash: txHash,
      );
      final decoded = QrFingerprint.decode(encoded)!;

      final recomputed = QrFingerprint.recompute(
        shipmentId: shipmentId,
        status: status,
        latestConfirmedTxHash: txHash,
      );

      expect(recomputed, decoded.fingerprint);
    });

    test('differs once the shipment progresses to a new status/transaction', () {
      final decoded = QrFingerprint.decode(
        QrFingerprint.encode(
          shipmentId: 'BV-2026-000011',
          status: ShipmentStatus.outForDelivery,
          latestConfirmedTxHash: '0xabc123deadbeef',
        ),
      )!;

      final recomputedAfterDelivery = QrFingerprint.recompute(
        shipmentId: 'BV-2026-000011',
        status: ShipmentStatus.delivered,
        latestConfirmedTxHash: '0xNEWTXHASHAFTERDELIVERY',
      );

      expect(
        recomputedAfterDelivery,
        isNot(decoded.fingerprint),
        reason: 'a fingerprint printed at one checkpoint must not silently match a later, different checkpoint',
      );
    });

    test('differs for a different shipment ID even with the same status and transaction hash', () {
      // Guards against a QR "matching" a shipment it was never printed
      // for — the ID itself must be part of what's hashed, not just
      // status+txHash.
      final a = QrFingerprint.recompute(
        shipmentId: 'BV-2026-000011',
        status: ShipmentStatus.shipped,
        latestConfirmedTxHash: '0xsame',
      );
      final b = QrFingerprint.recompute(
        shipmentId: 'BV-2026-000099',
        status: ShipmentStatus.shipped,
        latestConfirmedTxHash: '0xsame',
      );

      expect(a, isNot(b));
    });

    test('is deterministic — same inputs always produce the same fingerprint', () {
      String compute() => QrFingerprint.recompute(
            shipmentId: 'BV-2026-000011',
            status: ShipmentStatus.shipped,
            latestConfirmedTxHash: '0xabc',
          );

      expect(compute(), compute());
    });

    test('handles a null transaction hash (shipment just created, nothing confirmed yet)', () {
      expect(
        () => QrFingerprint.recompute(
          shipmentId: 'BV-2026-000011',
          status: ShipmentStatus.created,
          latestConfirmedTxHash: null,
        ),
        returnsNormally,
      );
    });
  });

  group('QrFingerprint.latestConfirmedTxHash', () {
    ShipmentEventModel event({
      required EventType type,
      required TxStatus status,
      String? txHash,
      required DateTime timestamp,
    }) {
      return ShipmentEventModel(
        eventId: 'evt-${timestamp.millisecondsSinceEpoch}',
        eventType: type,
        actorUid: 'uid-1',
        actorName: 'Test Actor',
        actorRole: UserRole.manufacturer,
        timestamp: timestamp,
        txHash: txHash,
        txStatus: status,
      );
    }

    test('returns null when there are no events', () {
      expect(QrFingerprint.latestConfirmedTxHash([]), isNull);
    });

    test('returns null when no event is confirmed', () {
      final events = [
        event(
          type: EventType.orderCreated,
          status: TxStatus.pending,
          txHash: '0xpending',
          timestamp: DateTime(2026, 1, 1),
        ),
      ];
      expect(QrFingerprint.latestConfirmedTxHash(events), isNull);
    });

    test('returns the most recent confirmed event\'s hash, ignoring later unconfirmed ones', () {
      final events = [
        event(
          type: EventType.orderCreated,
          status: TxStatus.confirmed,
          txHash: '0xfirst',
          timestamp: DateTime(2026, 1, 1),
        ),
        event(
          type: EventType.manufacturerVerified,
          status: TxStatus.confirmed,
          txHash: '0xsecond',
          timestamp: DateTime(2026, 1, 2),
        ),
        event(
          type: EventType.shipped,
          status: TxStatus.pending,
          txHash: '0xpending-latest',
          timestamp: DateTime(2026, 1, 3),
        ),
      ];

      // Events are ordered ascending by timestamp (matches
      // ShipmentService.streamEvents' .orderBy('timestamp')), so the last
      // CONFIRMED entry — not the last entry overall — is correct here.
      expect(QrFingerprint.latestConfirmedTxHash(events), '0xsecond');
    });
  });
}
