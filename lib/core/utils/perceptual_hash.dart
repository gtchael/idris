import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Pure-Dart perceptual image hashing (`dHash` + `pHash` DCT) for instant
/// local SQLite cache lookups and duplicate visual frame detection.
abstract final class PerceptualHash {
  /// Computes a 64-bit Difference Hash (`dHash`) encoded as a 16-char hex string.
  /// Resizes the image to 9x8 grayscale and compares adjacent horizontal pixels.
  static String? computeDHash(Uint8List imageBytes) {
    try {
      final decoded = img.decodeImage(imageBytes);
      if (decoded == null) return null;

      final resized = img.copyResize(
        decoded,
        width: 9,
        height: 8,
        interpolation: img.Interpolation.average,
      );

      BigInt bits = BigInt.zero;
      int bitIndex = 0;
      for (int y = 0; y < 8; y++) {
        for (int x = 0; x < 8; x++) {
          final left = resized.getPixel(x, y).luminanceNormalized;
          final right = resized.getPixel(x + 1, y).luminanceNormalized;
          if (left > right) {
            bits |= (BigInt.one << (63 - bitIndex));
          }
          bitIndex++;
        }
      }
      return bits.toUnsigned(64).toRadixString(16).padLeft(16, '0');
    } catch (_) {
      return null;
    }
  }

  /// Computes a 64-bit Discrete Cosine Transform Perceptual Hash (`pHash`)
  /// encoded as a 16-char hex string.
  static String? computePHash(Uint8List imageBytes) {
    try {
      final decoded = img.decodeImage(imageBytes);
      if (decoded == null) return null;

      const int size = 32;
      const int smallerSize = 8;
      final resized = img.copyResize(
        decoded,
        width: size,
        height: size,
        interpolation: img.Interpolation.linear,
      );

      final matrix = List.generate(
        size,
        (y) => List<double>.generate(
          size,
          (x) => resized.getPixel(x, y).luminanceNormalized * 255.0,
        ),
      );

      // Compute top-left 8x8 2D DCT coefficients
      final dctVals = <double>[];
      for (int u = 0; u < smallerSize; u++) {
        for (int v = 0; v < smallerSize; v++) {
          double sum = 0.0;
          for (int i = 0; i < size; i++) {
            final cosU = math.cos(((2 * i + 1) / (2.0 * size)) * u * math.pi);
            for (int j = 0; j < size; j++) {
              final cosV = math.cos(((2 * j + 1) / (2.0 * size)) * v * math.pi);
              sum += cosU * cosV * matrix[j][i];
            }
          }
          final cu = u == 0 ? 1.0 / math.sqrt2 : 1.0;
          final cv = v == 0 ? 1.0 / math.sqrt2 : 1.0;
          dctVals.add(sum * cu * cv * 0.25);
        }
      }

      // Exclude DC term [0] when computing median threshold
      final acTerms = dctVals.sublist(1)..sort();
      final median =
          (acTerms[acTerms.length ~/ 2 - 1] + acTerms[acTerms.length ~/ 2]) /
              2.0;

      BigInt bits = BigInt.zero;
      for (int i = 0; i < 64; i++) {
        if (dctVals[i] > median) {
          bits |= (BigInt.one << (63 - i));
        }
      }
      return bits.toUnsigned(64).toRadixString(16).padLeft(16, '0');
    } catch (_) {
      return computeDHash(imageBytes);
    }
  }

  /// Computes Hamming distance (0..64) between two 16-char hex hashes.
  static int hammingDistance(String hashA, String hashB) {
    if (hashA.length != 16 || hashB.length != 16) return 64;
    final a = BigInt.tryParse(hashA, radix: 16);
    final b = BigInt.tryParse(hashB, radix: 16);
    if (a == null || b == null) return 64;
    var xor = (a ^ b).toUnsigned(64);
    int distance = 0;
    while (xor > BigInt.zero) {
      distance += (xor & BigInt.one) == BigInt.one ? 1 : 0;
      xor = xor >> 1;
    }
    return distance;
  }
}
