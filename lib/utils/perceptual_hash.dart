import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// A deterministic, non-cryptographic image fingerprint — a "difference
/// hash" (dHash) — used to catch a class of fraud SHA-256 evidence hashing
/// cannot: a package swapped for a visually different one between two
/// supply-chain stages.
///
/// SHA-256 (see StorageService) proves a photo file wasn't altered *after*
/// it was recorded — it says nothing about whether the photographed object
/// is the same physical item as the previous stage's photo. If a package
/// is swapped and a fresh photo is taken of the substitute, that new photo
/// hashes and verifies perfectly fine on its own; the fraud is invisible
/// to a tamper-evidence check alone.
///
/// A perceptual hash instead measures visual *similarity*: two photos of
/// the same physical package, taken moments apart under similar lighting,
/// produce near-identical hashes even with minor angle/lighting
/// differences. Two photos of genuinely different objects produce hashes
/// that differ in roughly half their bits. This is plain, explainable
/// pixel-brightness comparison — no AI/ML, no trained model — consistent
/// with every other check in this app (see ShipmentIntegrityChecker).
class PerceptualHash {
  PerceptualHash._();

  /// Hamming distance (0–64) at or below which two evidence photos are
  /// considered to plausibly depict the same physical item. Chosen
  /// conservatively: ordinary differences in angle, lighting, or framing
  /// between two honest photos of the same package typically land well
  /// under this; two photos of different objects typically land well over
  /// it (dHash's expected distance between unrelated images is ~32/64).
  static const int similarityThreshold = 20;

  /// Computes a 64-bit difference hash, returned as a 16-character lowercase
  /// hex string. Returns null if the bytes can't be decoded as an image —
  /// callers should treat that as "no visual-consistency signal available"
  /// rather than a hard failure; this check is a fraud-detection aid, not
  /// a requirement for evidence to be accepted at all.
  static String? compute(Uint8List bytes) {
    try {
      final decoded = img.decodeImage(bytes);
      if (decoded == null) return null;

      // 9x8 so each of the 8 rows yields 8 left-vs-right comparisons = 64 bits.
      final resized = img.copyResize(decoded, width: 9, height: 8);

      final bits = StringBuffer();
      for (var y = 0; y < 8; y++) {
        for (var x = 0; x < 8; x++) {
          final left = resized.getPixel(x, y).luminance;
          final right = resized.getPixel(x + 1, y).luminance;
          bits.write(left < right ? '1' : '0');
        }
      }

      return BigInt.parse(bits.toString(), radix: 2).toRadixString(16).padLeft(16, '0');
    } catch (_) {
      return null;
    }
  }

  /// Number of differing bits between two hashes (0 = identical, 64 =
  /// completely inverted). Returns null if either hash is missing/invalid,
  /// so callers can distinguish "no signal" from "confirmed similar."
  static int? hammingDistance(String? hashA, String? hashB) {
    if (hashA == null || hashB == null) return null;
    try {
      final a = BigInt.parse(hashA, radix: 16);
      final b = BigInt.parse(hashB, radix: 16);
      var xor = a ^ b;
      var count = 0;
      while (xor > BigInt.zero) {
        if (xor & BigInt.one == BigInt.one) count++;
        xor >>= 1;
      }
      return count;
    } catch (_) {
      return null;
    }
  }

  /// True if two evidence photos are similar enough to plausibly be the
  /// same physical item, per [similarityThreshold]. Null inputs (no hash
  /// available for one or both sides) are treated as "can't tell" — not a
  /// mismatch, since this is a detection aid, not a strict gate.
  static bool isPlausiblySameItem(String? hashA, String? hashB) {
    final distance = hammingDistance(hashA, hashB);
    if (distance == null) return true;
    return distance <= similarityThreshold;
  }
}
