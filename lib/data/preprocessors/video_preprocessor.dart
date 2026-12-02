import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../../core/utils/perceptual_hash.dart';
import '../../domain/models/extracted_artifact.dart';
import 'image_preprocessor.dart';
import 'video_frame_extractor.dart';

/// Extracts evenly spaced keyframes from a video file across Web (HTML5 `<video>`
/// + `<canvas>`) and Native platforms (`fc_native_video_thumbnail` / `ffmpeg`),
/// deduplicates near-identical frames with `pHash`, and runs on-device OCR.
class VideoPreprocessor {
  final ImagePreprocessor _imagePreprocessor;

  VideoPreprocessor(this._imagePreprocessor);

  Future<ExtractedArtifact> processVideo({
    required String? filePath,
    Uint8List? rawBytes,
    String? fileName,
  }) async {
    String? sha256Hex;
    String? sha1Hex;
    int? fileSize = rawBytes?.length;

    if (rawBytes != null && rawBytes.isNotEmpty) {
      if (rawBytes.length <= 40 * 1024 * 1024) {
        sha256Hex = sha256.convert(rawBytes).toString();
        sha1Hex = sha1.convert(rawBytes).toString();
      }
    } else if (!kIsWeb && filePath != null && File(filePath).existsSync()) {
      final stat = await File(filePath).stat();
      fileSize = stat.size;
      if (stat.size <= 35 * 1024 * 1024) {
        final bytes = await File(filePath).readAsBytes();
        sha256Hex = sha256.convert(bytes).toString();
        sha1Hex = sha1.convert(bytes).toString();
      }
    }

    final rawFrames = await extractPlatformVideoFrames(
      filePath: filePath,
      rawBytes: rawBytes,
      fileName: fileName,
    );

    final keyframes = <VideoKeyframe>[];
    final seenHashes = <String>[];
    int frameIdx = 0;

    for (final rawFrame in rawFrames) {
      final bytes = rawFrame.bytes;
      if (bytes.isEmpty) continue;

      final phash = PerceptualHash.computePHash(bytes);
      if (phash != null) {
        final isDuplicate = seenHashes.any(
          (existing) => PerceptualHash.hammingDistance(existing, phash) <= 2,
        );
        if (isDuplicate && keyframes.isNotEmpty) {
          continue;
        }
        seenHashes.add(phash);
      }

      String? ocr;
      if (frameIdx < 3) {
        ocr = await _imagePreprocessor.runOcrSafe(bytes: bytes);
      }

      keyframes.add(
        VideoKeyframe(
          index: frameIdx,
          timestampMs: rawFrame.timestampMs,
          bytes: bytes,
          perceptualHash: phash,
          ocrText: ocr,
          selected: frameIdx < 3, // Pre-select first 3 distinct frames
        ),
      );
      frameIdx++;
    }

    final combinedOcr = keyframes
        .map((k) => k.ocrText)
        .whereType<String>()
        .where((s) => s.trim().isNotEmpty)
        .toSet()
        .join(' | ');

    final resolvedName =
        fileName ?? (filePath != null ? p.basename(filePath) : 'video.mp4');

    return ExtractedArtifact(
      primaryFilePath: filePath,
      primaryBytes: keyframes.isNotEmpty ? keyframes.first.bytes : null,
      fileName: resolvedName,
      mimeType: 'video/mp4',
      fileSizeBytes: fileSize,
      sha256Hex: sha256Hex,
      sha1Hex: sha1Hex,
      perceptualHash:
          keyframes.isNotEmpty ? keyframes.first.perceptualHash : null,
      ocrText: combinedOcr.isEmpty ? null : combinedOcr,
      keyframes: keyframes,
    );
  }
}
