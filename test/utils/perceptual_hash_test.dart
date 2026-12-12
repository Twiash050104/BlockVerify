import 'dart:math';
import 'dart:typed_data';

import 'package:blockverify/utils/perceptual_hash.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

Uint8List _solidColorJpeg(int r, int g, int b, {int width = 64, height = 64}) {
  final image = img.Image(width: width, height: height);
  img.fill(image, color: img.ColorRgb8(r, g, b));
  return Uint8List.fromList(img.encodeJpg(image));
}

/// A pseudo-random, richly-varied image (every pixel independently random)
/// — a stand-in for "two genuinely different photographs," which have
/// varied content throughout rather than one simple feature. Deterministic
/// per [seed] so tests are reproducible.
Uint8List _randomNoiseJpeg(int seed, {int width = 64, height = 64}) {
  final random = Random(seed);
  final image = img.Image(width: width, height: height);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      image.setPixel(x, y, img.ColorRgb8(random.nextInt(256), random.nextInt(256), random.nextInt(256)));
    }
  }
  return Uint8List.fromList(img.encodeJpg(image, quality: 100));
}

/// The same random image as [_randomNoiseJpeg] with [seed], but with a
/// small brightness nudge on every pixel — a stand-in for "the same
/// physical item, photographed again under slightly different lighting."
Uint8List _slightlyBrighterVariant(int seed, {int width = 64, height = 64}) {
  final random = Random(seed);
  final image = img.Image(width: width, height: height);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final r = min(255, random.nextInt(256) + 12);
      final g = min(255, random.nextInt(256) + 12);
      final b = min(255, random.nextInt(256) + 12);
      image.setPixel(x, y, img.ColorRgb8(r, g, b));
    }
  }
  return Uint8List.fromList(img.encodeJpg(image, quality: 100));
}

void main() {
  group('PerceptualHash.compute', () {
    test('produces a 16-character hex string for a valid image', () {
      final hash = PerceptualHash.compute(_solidColorJpeg(200, 100, 50));
      expect(hash, isNotNull);
      expect(hash!.length, 16);
      expect(RegExp(r'^[0-9a-f]{16}$').hasMatch(hash), isTrue);
    });

    test('returns null for bytes that are not a decodable image', () {
      final hash = PerceptualHash.compute(Uint8List.fromList([1, 2, 3, 4, 5]));
      expect(hash, isNull);
    });

    test('is deterministic — hashing the same image bytes twice gives the same hash', () {
      final bytes = _randomNoiseJpeg(1);
      expect(PerceptualHash.compute(bytes), PerceptualHash.compute(bytes));
    });
  });

  group('PerceptualHash.hammingDistance', () {
    test('is zero for two identical images', () {
      final bytes = _randomNoiseJpeg(7);
      final a = PerceptualHash.compute(bytes);
      final b = PerceptualHash.compute(bytes);
      expect(PerceptualHash.hammingDistance(a, b), 0);
    });

    test('is large for two independently-random, unrelated images', () {
      final a = PerceptualHash.compute(_randomNoiseJpeg(1));
      final b = PerceptualHash.compute(_randomNoiseJpeg(2));
      final distance = PerceptualHash.hammingDistance(a, b);
      expect(distance, isNotNull);
      expect(distance!, greaterThan(PerceptualHash.similarityThreshold));
    });

    test('returns null when either hash is null', () {
      final a = PerceptualHash.compute(_solidColorJpeg(0, 0, 0));
      expect(PerceptualHash.hammingDistance(a, null), isNull);
      expect(PerceptualHash.hammingDistance(null, a), isNull);
      expect(PerceptualHash.hammingDistance(null, null), isNull);
    });
  });

  group('PerceptualHash.isPlausiblySameItem', () {
    test('true for the same image compared to itself', () {
      final hash = PerceptualHash.compute(_randomNoiseJpeg(3));
      expect(PerceptualHash.isPlausiblySameItem(hash, hash), isTrue);
    });

    test('true for the same underlying content with a small lighting shift', () {
      final original = PerceptualHash.compute(_randomNoiseJpeg(5));
      final relit = PerceptualHash.compute(_slightlyBrighterVariant(5));
      expect(PerceptualHash.isPlausiblySameItem(original, relit), isTrue);
    });

    test('false for two independently-random, unrelated images', () {
      final a = PerceptualHash.compute(_randomNoiseJpeg(10));
      final b = PerceptualHash.compute(_randomNoiseJpeg(20));
      expect(PerceptualHash.isPlausiblySameItem(a, b), isFalse);
    });

    test('treats missing hashes as "no signal" rather than a mismatch', () {
      final hash = PerceptualHash.compute(_solidColorJpeg(50, 50, 50));
      expect(PerceptualHash.isPlausiblySameItem(hash, null), isTrue);
      expect(PerceptualHash.isPlausiblySameItem(null, null), isTrue);
    });
  });
}
