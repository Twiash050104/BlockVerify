import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../models/enums.dart';
import '../models/shipment_event_model.dart';

/// Ties a shipment's printed QR code to a specific on-chain checkpoint,
/// instead of just encoding a bare, unauthenticated shipment ID.
///
/// The QR encodes the shipment ID, the status at print time, and a short
/// fingerprint of `shipmentId | status | latest confirmed transaction hash`
/// — the real Ethereum transaction that produced that status. Re-deriving
/// the same fingerprint from the shipment's current data at scan time
/// proves the label still matches its on-chain record; a mismatch means
/// the shipment has moved on since the label was printed (expected for an
/// old label) or the code doesn't correspond to any real checkpoint at all
/// (a red flag). This is a checkpoint fingerprint, not a cryptographic
/// signature — anyone can read the same public chain data, so it detects
/// stale/altered labels rather than defending against a forger with chain
/// access.
class QrFingerprint {
  static const _prefix = 'BV1';

  static String encode({
    required String shipmentId,
    required ShipmentStatus status,
    required String? latestConfirmedTxHash,
  }) {
    final fp = _hash(shipmentId, status.storageValue, latestConfirmedTxHash);
    return '$_prefix|$shipmentId|${status.storageValue}|$fp';
  }

  /// Parses a scanned value. Returns null if it isn't a recognized
  /// fingerprinted BlockVerify code — callers should then fall back to
  /// treating the raw scanned text as a plain (legacy) shipment ID.
  static QrPayload? decode(String raw) {
    final parts = raw.split('|');
    if (parts.length != 4 || parts[0] != _prefix) return null;
    try {
      final status = ShipmentStatusX.fromStorage(parts[2]);
      return QrPayload(shipmentId: parts[1], status: status, fingerprint: parts[3]);
    } catch (_) {
      return null;
    }
  }

  /// Recomputes the fingerprint from the shipment's current data, for
  /// comparison against a scanned [QrPayload.fingerprint].
  static String recompute({
    required String shipmentId,
    required ShipmentStatus status,
    required String? latestConfirmedTxHash,
  }) => _hash(shipmentId, status.storageValue, latestConfirmedTxHash);

  static String _hash(String shipmentId, String status, String? latestConfirmedTxHash) {
    final input = '$shipmentId|$status|${latestConfirmedTxHash ?? ''}';
    return sha256.convert(utf8.encode(input)).toString().substring(0, 16);
  }

  /// The most recent CONFIRMED event's transaction hash — the real
  /// on-chain checkpoint a fingerprint is tied to. Assumes [events] is
  /// ordered ascending by timestamp (see ShipmentService.streamEvents).
  static String? latestConfirmedTxHash(List<ShipmentEventModel> events) {
    for (final event in events.reversed) {
      if (event.txStatus == TxStatus.confirmed && event.txHash != null) return event.txHash;
    }
    return null;
  }
}

class QrPayload {
  const QrPayload({required this.shipmentId, required this.status, required this.fingerprint});

  final String shipmentId;
  final ShipmentStatus status;
  final String fingerprint;
}
