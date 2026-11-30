import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:fc_native_video_thumbnail/fc_native_video_thumbnail.dart';
import 'package:fc_native_video_thumbnail/fc_native_video_thumbnail_platform_interface.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../../core/utils/perceptual_hash.dart';
import '../../domain/models/extracted_artifact.dart';
import 'image_preprocessor.dart';

/// Extracts 4–6 evenly spaced keyframes from a video file using native platform
/// decoders (`fc_native_video_thumbnail`), deduplicates near-identical frames
/// with `pHash`, and runs on-device OCR on extracted keyframes.
class VideoPreprocessor {
  final ImagePreprocessor _imagePreprocessor;
  final FcNativeVideoThumbnail _thumbnailer = FcNativeVideoThumbnail();

  VideoPreprocessor(this._imagePreprocessor);

  static const List<int> _candidateTimestampsMs = [
    500,
    2500,
    5500,
    9500,
    15000,
    22000,
  ];

  Future<ExtractedArtifact> processVideo({
    required String? filePath,
    Uint8List? rawBytes,
    String? fileName,
  }) async {
    String? sha256Hex;
    String? sha1Hex;
    int? fileSize = rawBytes?.length;

    if (rawBytes != null) {
      sha256Hex = sha256.convert(rawBytes).toString();
      sha1Hex = sha1.convert(rawBytes).toString();
    } else if (!kIsWeb && filePath != null && File(filePath).existsSync()) {
      final stat = await File(filePath).stat();
      fileSize = stat.size;
      if (stat.size <= 35 * 1024 * 1024) {
        final bytes = await File(filePath).readAsBytes();
        sha256Hex = sha256.convert(bytes).toString();
        sha1Hex = sha1.convert(bytes).toString();
      }
    }

    final keyframes = <VideoKeyframe>[];
    if (!kIsWeb && filePath != null && filePath.isNotEmpty) {
      final seenHashes = <String>[];
      int frameIdx = 0;

      for (final tsMs in _candidateTimestampsMs) {
        try {
          final bytes = await _thumbnailer.saveThumbnailToBytes(
            srcFile: filePath,
            width: 640,
            height: 360,
            format: 'jpeg',
            quality: 85,
            at: FcVideoThumbnailTime(
              tsMs,
              FcVideoThumbnailTimeUnit.milliseconds,
            ),
          );
          if (bytes == null || bytes.isEmpty) continue;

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
              timestampMs: tsMs,
              bytes: bytes,
              perceptualHash: phash,
              ocrText: ocr,
              selected: frameIdx < 3, // Pre-select first 3 distinct frames
            ),
          );
          frameIdx++;
        } catch (_) {
          // Safe fallback on platforms or codecs that don't support arbitrary seek
          if (keyframes.isEmpty && tsMs == _candidateTimestampsMs.first) {
            try {
              final firstFrame = await _thumbnailer.saveThumbnailToBytes(
                srcFile: filePath,
                width: 640,
                height: 360,
                format: 'jpeg',
                quality: 85,
              );
              if (firstFrame != null && firstFrame.isNotEmpty) {
                final phash = PerceptualHash.computePHash(firstFrame);
                final ocr = await _imagePreprocessor.runOcrSafe(
                  bytes: firstFrame,
                );
                keyframes.add(
                  VideoKeyframe(
                    index: 0,
                    timestampMs: 0,
                    bytes: firstFrame,
                    perceptualHash: phash,
                    ocrText: ocr,
                    selected: true,
                  ),
                );
              }
            } catch (_) {}
          }
          break;
        }
      }
    }

    final combinedOcr = keyframes
        .map((k) => k.ocrText)
        .whereType<String>()
        .where((s) => s.trim().isNotEmpty)
        .toSet()
        .join(' | ');

    return ExtractedArtifact(
      primaryFilePath: filePath,
      primaryBytes: keyframes.isNotEmpty ? keyframes.first.bytes : null,
      fileName:
          fileName ?? (filePath != null ? p.basename(filePath) : 'video.mp4'),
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
