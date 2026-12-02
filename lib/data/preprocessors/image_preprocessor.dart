import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:exif/exif.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image/image.dart' as img;
import 'package:image_cropper/image_cropper.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/perceptual_hash.dart';
import '../../domain/models/extracted_artifact.dart';

/// Local-first Image Preprocessor:
/// - Interactive crop/rotate (`image_cropper`)
/// - Local EXIF camera/timestamp/GPS metadata parser (`exif`)
/// - Pure-Dart `pHash` perceptual fingerprint (`image`) + SHA-1 & SHA-256 (`crypto`)
/// - On-device OCR (`google_mlkit_text_recognition` on Android/iOS with safe fallback)
class ImagePreprocessor {
  /// Launches native interactive cropper on Android/iOS (returns null if canceled).
  Future<String?> cropImageInteractively(
    BuildContext context,
    String sourcePath,
  ) async {
    if (kIsWeb) return sourcePath;
    if (defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS) {
      return sourcePath;
    }

    try {
      final cropped = await ImageCropper().cropImage(
        sourcePath: sourcePath,
        compressQuality: 92,
        uiSettings: [
          AndroidUiSettings(
            toolbarTitle: 'Isolate Visual Subject',
            toolbarColor: AppColors.darkBackground,
            toolbarWidgetColor: Colors.white,
            activeControlsWidgetColor: AppColors.electricCobalt,
            backgroundColor: AppColors.darkBackground,
            lockAspectRatio: false,
          ),
          IOSUiSettings(
            title: 'Isolate Visual Subject',
            aspectRatioLockEnabled: false,
          ),
        ],
      );
      return cropped?.path;
    } catch (_) {
      return sourcePath;
    }
  }

  /// Extracts hashes, EXIF metadata, dimensions, and on-device OCR from an image.
  Future<ExtractedArtifact> processImage({
    required Uint8List bytes,
    String? filePath,
    String? fileName,
  }) async {
    final sha256Hex = sha256.convert(bytes).toString();
    final sha1Hex = sha1.convert(bytes).toString();
    final phash = PerceptualHash.computePHash(bytes);

    final exifMap = await _extractExif(bytes);
    final ocrText = await runOcrSafe(bytes: bytes, filePath: filePath);

    return ExtractedArtifact(
      primaryFilePath: filePath,
      primaryBytes: bytes,
      fileName: fileName ?? (filePath != null ? p.basename(filePath) : 'image.jpg'),
      mimeType: _guessImageMime(fileName ?? filePath ?? ''),
      fileSizeBytes: bytes.length,
      sha256Hex: sha256Hex,
      sha1Hex: sha1Hex,
      perceptualHash: phash,
      exifData: exifMap,
      ocrText: ocrText,
    );
  }

  Future<Map<String, String>> _extractExif(Uint8List bytes) async {
    final out = <String, String>{};
    try {
      final decoded = img.decodeImage(bytes);
      if (decoded != null) {
        out['Dimensions'] = '${decoded.width} × ${decoded.height} px';
      }
    } catch (_) {}

    try {
      final tags = await readExifFromBytes(bytes);
      const wantedKeys = {
        'Image Make': 'Camera Make',
        'Image Model': 'Camera Model',
        'EXIF DateTimeOriginal': 'Captured At',
        'Image DateTime': 'Modified At',
        'Image Orientation': 'Orientation',
        'EXIF LensModel': 'Lens',
        'EXIF FocalLength': 'Focal Length',
        'EXIF ISOSpeedRatings': 'ISO',
        'Image Software': 'Software',
        'GPS GPSLatitude': 'GPS Latitude',
        'GPS GPSLatitudeRef': 'GPS Lat Ref',
        'GPS GPSLongitude': 'GPS Longitude',
        'GPS GPSLongitudeRef': 'GPS Lon Ref',
      };

      wantedKeys.forEach((exifKey, label) {
        final tag = tags[exifKey];
        if (tag != null) {
          final printable = tag.printable.trim();
          if (printable.isNotEmpty && printable != '[]') {
            out[label] = printable;
          }
        }
      });
    } catch (_) {}

    return out;
  }

  /// Runs Google ML Kit on-device Text Recognition on Android/iOS,
  /// safely returning null on Web/Desktop without crashing.
  Future<String?> runOcrSafe({
    required Uint8List bytes,
    String? filePath,
  }) async {
    if (kIsWeb) return null;
    if (defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS) {
      return null;
    }

    String? targetPath = filePath;
    File? tempCreated;
    TextRecognizer? recognizer;
    try {
      if (targetPath == null || targetPath.isEmpty || !File(targetPath).existsSync()) {
        final tempDir = await getTemporaryDirectory();
        tempCreated = File(
          p.join(
            tempDir.path,
            'idris_ocr_${DateTime.now().microsecondsSinceEpoch}.jpg',
          ),
        );
        await tempCreated.writeAsBytes(bytes, flush: true);
        targetPath = tempCreated.path;
      }

      recognizer = TextRecognizer(script: TextRecognitionScript.latin);
      final inputImage = InputImage.fromFilePath(targetPath);
      final recognized = await recognizer.processImage(inputImage);
      final text = recognized.text.trim();
      return text.isEmpty ? null : text;
    } catch (_) {
      return null;
    } finally {
      try {
        await recognizer?.close();
      } catch (_) {}
      if (tempCreated != null) {
        try {
          if (await tempCreated.exists()) {
            await tempCreated.delete();
          }
        } catch (_) {}
      }
    }
  }

  String _guessImageMime(String name) {
    final lower = name.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.avif')) return 'image/avif';
    if (lower.endsWith('.heic') || lower.endsWith('.heif')) return 'image/heic';
    if (lower.endsWith('.gif')) return 'image/gif';
    return 'image/jpeg';
  }
}
