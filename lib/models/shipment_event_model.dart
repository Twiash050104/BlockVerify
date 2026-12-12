import 'package:cloud_firestore/cloud_firestore.dart';

import 'enums.dart';

/// Firestore: shipments/{shipmentId}/events/{eventId}
///
/// One doc per state transition recorded on-chain (see ARCHITECTURE.md
/// section 6 for which UI actions emit which event types).
class ShipmentEventModel {
  final String eventId;
  final EventType eventType;

  final String actorUid;
  final String actorName;
  final UserRole actorRole;

  final DateTime timestamp;

  /// Optional free-text note captured alongside evidence (e.g. "Package
  /// sealed properly.").
  final String? note;

  /// Nullable — pure status events (e.g. ORDER_CREATED) have no evidence.
  final String? evidenceId;
  final String? evidenceHash;

  final String? txHash;
  final TxStatus txStatus;
  final String? blockExplorerUrl;

  const ShipmentEventModel({
    required this.eventId,
    required this.eventType,
    required this.actorUid,
    required this.actorName,
    required this.actorRole,
    required this.timestamp,
    this.note,
    this.evidenceId,
    this.evidenceHash,
    this.txHash,
    this.txStatus = TxStatus.none,
    this.blockExplorerUrl,
  });

  factory ShipmentEventModel.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data()!;
    return ShipmentEventModel(
      eventId: doc.id,
      eventType: EventTypeX.fromStorage(data['eventType'] as String),
      actorUid: data['actorUid'] as String,
      actorName: data['actorName'] as String,
      actorRole: UserRoleX.fromStorage(data['actorRole'] as String),
      timestamp: (data['timestamp'] as Timestamp).toDate(),
      note: data['note'] as String?,
      evidenceId: data['evidenceId'] as String?,
      evidenceHash: data['evidenceHash'] as String?,
      txHash: data['txHash'] as String?,
      txStatus: TxStatusX.fromStorage(data['txStatus'] as String?),
      blockExplorerUrl: data['blockExplorerUrl'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'eventType': eventType.storageValue,
      'actorUid': actorUid,
      'actorName': actorName,
      'actorRole': actorRole.storageValue,
      'timestamp': Timestamp.fromDate(timestamp),
      'note': note,
      'evidenceId': evidenceId,
      'evidenceHash': evidenceHash,
      'txHash': txHash,
      'txStatus': txStatus.storageValue,
      'blockExplorerUrl': blockExplorerUrl,
    };
  }
}
