import 'package:cloud_firestore/cloud_firestore.dart';

import 'enums.dart';

/// Firestore: issues/{issueId}  (issueId e.g. "ISS-0001")
///
/// originStage is set once at creation and never changes — it is what lets
/// the app restrict OPEN -> UNDER_REVIEW -> RESOLVED transitions to the
/// stage that actually owns the issue (brief section 16).
class IssueModel {
  final String issueId;
  final String shipmentId;
  final IssueOriginStage originStage;

  /// Copied from the parent shipment at creation time so role-scoped
  /// queries (and Firestore rules) can filter directly on this document
  /// instead of joining back to the shipment doc for every read.
  final String manufacturerId;
  final String hubId;
  final String customerId;

  final String reportedByUid;
  final String reportedByName;

  final IssueType issueType;
  final String description;

  final String? evidenceId;
  final String? evidenceHash;

  final IssueStatus status;

  final String? resolutionNote;
  final String? resolvedByUid;
  final DateTime? resolvedAt;

  final DateTime createdAt;
  final DateTime updatedAt;

  const IssueModel({
    required this.issueId,
    required this.shipmentId,
    required this.originStage,
    required this.manufacturerId,
    required this.hubId,
    required this.customerId,
    required this.reportedByUid,
    required this.reportedByName,
    required this.issueType,
    required this.description,
    this.evidenceId,
    this.evidenceHash,
    required this.status,
    this.resolutionNote,
    this.resolvedByUid,
    this.resolvedAt,
    required this.createdAt,
    required this.updatedAt,
  });

  factory IssueModel.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data()!;
    return IssueModel(
      issueId: doc.id,
      shipmentId: data['shipmentId'] as String,
      originStage: IssueOriginStageX.fromStorage(
        data['originStage'] as String,
      ),
      manufacturerId: data['manufacturerId'] as String,
      hubId: data['hubId'] as String,
      customerId: data['customerId'] as String,
      reportedByUid: data['reportedByUid'] as String,
      reportedByName: data['reportedByName'] as String,
      issueType: IssueTypeX.fromStorage(data['issueType'] as String),
      description: data['description'] as String,
      evidenceId: data['evidenceId'] as String?,
      evidenceHash: data['evidenceHash'] as String?,
      status: IssueStatusX.fromStorage(data['status'] as String),
      resolutionNote: data['resolutionNote'] as String?,
      resolvedByUid: data['resolvedByUid'] as String?,
      resolvedAt: (data['resolvedAt'] as Timestamp?)?.toDate(),
      createdAt: (data['createdAt'] as Timestamp).toDate(),
      updatedAt: (data['updatedAt'] as Timestamp).toDate(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'shipmentId': shipmentId,
      'originStage': originStage.storageValue,
      'manufacturerId': manufacturerId,
      'hubId': hubId,
      'customerId': customerId,
      'reportedByUid': reportedByUid,
      'reportedByName': reportedByName,
      'issueType': issueType.storageValue,
      'description': description,
      'evidenceId': evidenceId,
      'evidenceHash': evidenceHash,
      'status': status.storageValue,
      'resolutionNote': resolutionNote,
      'resolvedByUid': resolvedByUid,
      'resolvedAt': resolvedAt == null ? null : Timestamp.fromDate(resolvedAt!),
      'createdAt': Timestamp.fromDate(createdAt),
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }
}

/// Firestore: issues/{issueId}/statusHistory/{entryId}
///
/// One doc per OPEN -> UNDER_REVIEW -> RESOLVED transition, each tied to its
/// own blockchain transaction so issue resolution has an audit trail too.
class IssueStatusHistoryEntry {
  final String entryId;
  final IssueStatus status;
  final String actorUid;
  final String actorName;
  final DateTime timestamp;
  final String? txHash;
  final TxStatus txStatus;

  const IssueStatusHistoryEntry({
    required this.entryId,
    required this.status,
    required this.actorUid,
    required this.actorName,
    required this.timestamp,
    this.txHash,
    this.txStatus = TxStatus.none,
  });

  factory IssueStatusHistoryEntry.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data()!;
    return IssueStatusHistoryEntry(
      entryId: doc.id,
      status: IssueStatusX.fromStorage(data['status'] as String),
      actorUid: data['actorUid'] as String,
      actorName: data['actorName'] as String,
      timestamp: (data['timestamp'] as Timestamp).toDate(),
      txHash: data['txHash'] as String?,
      txStatus: TxStatusX.fromStorage(data['txStatus'] as String?),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'status': status.storageValue,
      'actorUid': actorUid,
      'actorName': actorName,
      'timestamp': Timestamp.fromDate(timestamp),
      'txHash': txHash,
      'txStatus': txStatus.storageValue,
    };
  }
}
