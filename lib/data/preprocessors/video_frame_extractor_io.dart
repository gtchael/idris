import 'dart:io';
import 'dart:typed_data';

import 'package:fc_native_video_thumbnail/fc_native_video_thumbnail.dart';
import 'package:fc_native_video_thumbnail/fc_native_video_thumbnail_platform_interface.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'video_frame_extractor.dart';

const List<int> _candidateTimestampsMs = [
  500,
  2500,
  5500,
  9500,
  15000,
  22000,
];

/// Native (Android, iOS, Windows, macOS, Linux) video keyframe extractor.
Future<List<RawVideoFrame>> extractVideoFramesImpl({
  required String? filePath,
  required Uint8List? rawBytes,
  required String? fileName,
}) async {
  String? workingPath = filePath;
  File? tempVideoFile;

  // If only bytes were supplied (e.g. from certain pickers), spill to a temp file
  if ((workingPath == null || workingPath.isEmpty || !File(workingPath).existsSync()) &&
      rawBytes != null &&
      rawBytes.isNotEmpty) {
    try {
      final tmpDir = await getTemporaryDirectory();
      final ext = p.extension(fileName ?? 'clip.mp4');
      tempVideoFile = File(
        p.join(
          tmpDir.path,
          'idris_vid_${DateTime.now().millisecondsSinceEpoch}${ext.isEmpty ? '.mp4' : ext}',
        ),
      );
      await tempVideoFile.writeAsBytes(rawBytes, flush: true);
      workingPath = tempVideoFile.path;
    } catch (_) {}
  }

  if (workingPath == null || workingPath.isEmpty || !File(workingPath).existsSync()) {
    return const [];
  }

  try {
    final frames = <RawVideoFrame>[];
    final thumbnailer = FcNativeVideoThumbnail();

    if (Platform.isWindows) {
      // Optional: if user has ffmpeg on PATH, extract multiple evenly spaced frames
      final ffmpegFrames = await _tryExtractWithFfmpeg(workingPath);
      if (ffmpegFrames.isNotEmpty) {
        return ffmpegFrames;
      }

      // Windows shell thumbnailer does NOT support `at:` seeking — omit `at:` cleanly
      try {
        final bytes = await thumbnailer.saveThumbnailToBytes(
          srcFile: workingPath,
          width: 640,
          height: 640,
          format: 'jpeg',
          quality: 88,
        );
        if (bytes != null && bytes.isNotEmpty) {
          frames.add(RawVideoFrame(timestampMs: 0, bytes: bytes));
          return frames;
        }
      } catch (_) {}

      // Fallback via temp file if in-memory extraction returned null
      try {
        final tmpDir = await getTemporaryDirectory();
        final outFile = File(
          p.join(
            tmpDir.path,
            'idris_thumb_${DateTime.now().millisecondsSinceEpoch}.jpg',
          ),
        );
        final ok = await thumbnailer.saveThumbnailToFile(
          srcFile: workingPath,
          destFile: outFile.path,
          width: 640,
          height: 640,
          format: 'jpeg',
          quality: 88,
        );
        if (ok && outFile.existsSync()) {
          final bytes = await outFile.readAsBytes();
          if (bytes.isNotEmpty) {
            frames.add(RawVideoFrame(timestampMs: 0, bytes: bytes));
          }
          await outFile.delete().catchError((_) => outFile);
        }
      } catch (_) {}

      return frames;
    }

    // Android, iOS, macOS, Linux: seek across candidate timestamps
    for (final tsMs in _candidateTimestampsMs) {
      try {
        final bytes = await thumbnailer.saveThumbnailToBytes(
          srcFile: workingPath,
          width: 640,
          height: 360,
          format: 'jpeg',
          quality: 85,
          at: FcVideoThumbnailTime(
            tsMs,
            FcVideoThumbnailTimeUnit.milliseconds,
          ),
        );
        if (bytes != null && bytes.isNotEmpty) {
          frames.add(RawVideoFrame(timestampMs: tsMs, bytes: bytes));
        }
      } catch (_) {
        // Short videos will fail past EOF; keep trying or fall back below
        continue;
      }
    }

    // Fallback to default un-seeked frame if every seek failed
    if (frames.isEmpty) {
      try {
        final firstFrame = await thumbnailer.saveThumbnailToBytes(
          srcFile: workingPath,
          width: 640,
          height: 360,
          format: 'jpeg',
          quality: 85,
        );
        if (firstFrame != null && firstFrame.isNotEmpty) {
          frames.add(RawVideoFrame(timestampMs: 0, bytes: firstFrame));
        }
      } catch (_) {}
    }

    return frames;
  } finally {
    if (tempVideoFile != null && tempVideoFile.existsSync()) {
      await tempVideoFile.delete().catchError((_) => tempVideoFile!);
    }
  }
}

Future<List<RawVideoFrame>> _tryExtractWithFfmpeg(String videoPath) async {
  try {
    final tmpDir = await getTemporaryDirectory();
    final workDir = Directory(
      p.join(tmpDir.path, 'idris_ff_${DateTime.now().millisecondsSinceEpoch}'),
    );
    await workDir.create(recursive: true);

    try {
      final outPattern = p.join(workDir.path, 'frame_%02d.jpg');
      final proc = await Process.run(
        'ffmpeg',
        [
          '-y',
          '-i',
          videoPath,
          '-vf',
          'fps=0.5,scale=640:-2',
          '-vframes',
          '5',
          '-q:v',
          '3',
          outPattern,
        ],
      );
      if (proc.exitCode != 0) return const [];

      final files = workDir
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.jpg'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));

      final result = <RawVideoFrame>[];
      for (int i = 0; i < files.length; i++) {
        final bytes = await files[i].readAsBytes();
        if (bytes.isNotEmpty) {
          result.add(RawVideoFrame(timestampMs: i * 2000, bytes: bytes));
        }
      }
      return result;
    } finally {
      await workDir.delete(recursive: true).catchError((_) => workDir);
    }
  } catch (_) {
    // ffmpeg not installed — silently fall back to native thumbnailer
    return const [];
  }
}
