import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:firebase_storage/firebase_storage.dart';

import '../models/enums.dart';
import '../utils/perceptual_hash.dart';

/// Result of capturing and uploading one piece of evidence, ready to be
/// written into an EvidenceModel by the caller.
class CapturedEvidence {
  const CapturedEvidence({
    required this.storagePath,
    required this.downloadUrl,
    required this.sha256Hash,
    required this.perceptualHash,
  });

  final String storagePath;
  final String downloadUrl;

  /// 64-character lowercase hex SHA-256 of the exact uploaded bytes.
  final String sha256Hash;

  /// A perceptual (visual-similarity) fingerprint of the photo, used to
  /// detect a package swapped for a different one between supply-chain
  /// stages — see PerceptualHash. Null if the bytes couldn't be decoded
  /// as an image; the upload still succeeds either way.
  final String? perceptualHash;
}

class StorageException implements Exception {
  StorageException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Uploads evidence images to Firebase Storage at
/// shipments/{shipmentId}/{stage}/{evidenceId}.jpg and computes their
/// SHA-256 hash client-side, before upload, on the exact bytes sent
/// (brief section 25 — the hash must correspond to a real computation).
class StorageService {
  StorageService({FirebaseStorage? storage}) : _storage = storage ?? FirebaseStorage.instance;

  final FirebaseStorage _storage;

  Future<CapturedEvidence> uploadEvidence({
    required File imageFile,
    required String shipmentId,
    required EvidenceStage stage,
    required String evidenceId,
  }) async {
    try {
      final bytes = await imageFile.readAsBytes();
      final hash = sha256.convert(bytes).toString();
      final perceptualHash = PerceptualHash.compute(bytes);

      final ref = _storage.ref('shipments/$shipmentId/${stage.storageValue}/$evidenceId.jpg');
      await ref.putData(bytes, SettableMetadata(contentType: 'image/jpeg'));
      final downloadUrl = await ref.getDownloadURL();

      return CapturedEvidence(
        storagePath: ref.fullPath,
        downloadUrl: downloadUrl,
        sha256Hash: hash,
        perceptualHash: perceptualHash,
      );
    } catch (_) {
      throw StorageException('Failed to upload evidence. Please check your connection and try again.');
    }
  }

  /// Downloads the bytes currently stored at [storagePath] and recomputes
  /// their SHA-256 hash — used by the evidence-integrity demo to prove the
  /// comparison is a real computation, not a canned result (brief section 35).
  Future<String> recomputeHash(String storagePath) async {
    try {
      final bytes = await _storage.ref(storagePath).getData(10 * 1024 * 1024);
      if (bytes == null) {
        throw StorageException('Could not download evidence for verification.');
      }
      return sha256.convert(bytes).toString();
    } on StorageException {
      rethrow;
    } catch (_) {
      throw StorageException('Could not download evidence for verification.');
    }
  }

  /// SHA-256 of an arbitrary local file — used by the integrity demo screen
  /// to let a user pick any image and check it against a recorded hash.
  Future<String> hashLocalFile(File file) async {
    final bytes = await file.readAsBytes();
    return sha256.convert(bytes).toString();
  }
}
