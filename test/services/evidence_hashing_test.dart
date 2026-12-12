// Tests the SHA-256 evidence-hashing behavior BlockVerify's whole
// tamper-detection story rests on: StorageService.uploadEvidence,
// recomputeHash, and hashLocalFile (lib/services/storage_service.dart) all
// do exactly `sha256.convert(bytes).toString()` on real file bytes.
//
// StorageService itself can't be unit-tested directly — its constructor
// reaches for FirebaseStorage.instance, which needs a running Firebase app
// (an emulator or a mocked platform channel), unavailable in a plain
// `flutter test` run. What's tested here instead is the exact hashing
// primitive it relies on, exercised the same way the service uses it: on
// real bytes, via package:crypto — the actual property the app's
// evidence-integrity and QR-fingerprint features depend on being true.
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('evidence hashing (SHA-256)', () {
    test('matches the well-known SHA-256 test vector for "abc"', () {
      // A standard cryptographic test vector (FIPS 180-4) — confirms the
      // app is using a real, standards-compliant SHA-256 implementation,
      // not something bespoke that merely looks like a hash.
      final digest = sha256.convert(utf8.encode('abc')).toString();
      expect(digest, 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad');
    });

    test('is deterministic — hashing the same bytes twice gives the same result', () {
      final bytes = utf8.encode('a package photo, as raw bytes');
      final first = sha256.convert(bytes).toString();
      final second = sha256.convert(bytes).toString();
      expect(first, second);
    });

    test('a single-byte change produces a completely different hash (avalanche effect)', () {
      // This is the concrete property that makes evidence tampering
      // detectable: swapping or editing a photo — even by one pixel —
      // cannot produce a hash that coincidentally matches the original.
      final original = sha256.convert(utf8.encode('package sealed, condition good')).toString();
      final tampered = sha256.convert(utf8.encode('package sealed, condition Good')).toString();

      expect(original, isNot(tampered));
      // Genuinely different digests, not just a partial drift — count how
      // many hex characters differ and require the majority to.
      var differingChars = 0;
      for (var i = 0; i < original.length; i++) {
        if (original[i] != tampered[i]) differingChars++;
      }
      expect(differingChars, greaterThan(original.length ~/ 2));
    });

    test('hashing real file bytes on disk matches hashing the same bytes in memory', () async {
      // Mirrors what StorageService.hashLocalFile actually does:
      // File.readAsBytes() followed by sha256.convert(). Uses a real
      // temporary file so the read path is genuinely exercised, not
      // assumed.
      final tempDir = await Directory.systemTemp.createTemp('blockverify_hash_test');
      final file = File('${tempDir.path}/evidence.jpg');
      final content = utf8.encode('fake jpeg bytes for test purposes');
      await file.writeAsBytes(content);

      try {
        final fromFile = sha256.convert(await file.readAsBytes()).toString();
        final fromMemory = sha256.convert(content).toString();
        expect(fromFile, fromMemory);
      } finally {
        await tempDir.delete(recursive: true);
      }
    });

    test('two different pieces of evidence never coincidentally hash the same', () {
      final hashes = {
        sha256.convert(utf8.encode('evidence 1')).toString(),
        sha256.convert(utf8.encode('evidence 2')).toString(),
        sha256.convert(utf8.encode('evidence 3')).toString(),
      };
      expect(hashes, hasLength(3));
    });
  });
}
