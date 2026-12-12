import 'package:cloud_firestore/cloud_firestore.dart';

import 'enums.dart';

/// Firestore: shipments/{shipmentId}/evidence/{evidenceId}
///
/// Storage: shipments/{shipmentId}/{stage}/{evidenceId}.jpg (Firebase Storage)
class EvidenceModel {
  final String evidenceId;
  final EvidenceStage stage;
  final String storagePath;
  final String downloadUrl;

  /// 64-character lowercase hex SHA-256 of the exact bytes that were
  /// uploaded, computed client-side before upload.
  final String sha256Hash;

  /// 16-character hex perceptual (visual-similarity) hash — see
  /// PerceptualHash. Null for evidence captured before this feature
  /// existed, or if the image couldn't be decoded.
  final String? perceptualHash;

  final String? note;
  final String capturedByUid;
  final String capturedByName;
  final DateTime timestamp;

  const EvidenceModel({
    required this.evidenceId,
    required this.stage,
    required this.storagePath,
    required this.downloadUrl,
    required this.sha256Hash,
    this.perceptualHash,
    this.note,
    required this.capturedByUid,
    required this.capturedByName,
    required this.timestamp,
  });

  factory EvidenceModel.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data()!;
    return EvidenceModel(
      evidenceId: doc.id,
      stage: EvidenceStageX.fromStorage(data['stage'] as String),
      storagePath: data['storagePath'] as String,
      downloadUrl: data['downloadUrl'] as String,
      sha256Hash: data['sha256Hash'] as String,
      perceptualHash: data['perceptualHash'] as String?,
      note: data['note'] as String?,
      capturedByUid: data['capturedByUid'] as String,
      capturedByName: data['capturedByName'] as String,
      timestamp: (data['timestamp'] as Timestamp).toDate(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'stage': stage.storageValue,
      'storagePath': storagePath,
      'downloadUrl': downloadUrl,
      'sha256Hash': sha256Hash,
      'perceptualHash': perceptualHash,
      'note': note,
      'capturedByUid': capturedByUid,
      'capturedByName': capturedByName,
      'timestamp': Timestamp.fromDate(timestamp),
    };
  }
}
