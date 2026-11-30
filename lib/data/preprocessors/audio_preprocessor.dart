import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../../domain/models/extracted_artifact.dart';

/// Local-first Audio Preprocessor supporting 10–15s microphone clip capture
/// (`record`) and `.mp3` / `.wav` / `.m4a` audio file imports.
class AudioPreprocessor {
  AudioRecorder? _recorder;
  DateTime? _recordingStartedAt;

  Future<bool> startMicRecording() async {
    _recorder ??= AudioRecorder();
    final hasPerm = await _recorder!.hasPermission();
    if (!hasPerm) return false;

    String targetPath = 'idris_clip.m4a';
    if (!kIsWeb) {
      final tempDir = await getTemporaryDirectory();
      targetPath = p.join(
        tempDir.path,
        'idris_mic_${DateTime.now().millisecondsSinceEpoch}.m4a',
      );
    }

    _recordingStartedAt = DateTime.now();
    await _recorder!.start(
      const RecordConfig(
        encoder: AudioEncoder.aacLc,
        bitRate: 128000,
        sampleRate: 44100,
      ),
      path: targetPath,
    );
    return true;
  }

  Future<ExtractedArtifact?> stopMicRecording() async {
    if (_recorder == null) return null;
    final path = await _recorder!.stop();
    final elapsedSeconds = _recordingStartedAt != null
        ? DateTime.now().difference(_recordingStartedAt!).inSeconds
        : null;
    _recordingStartedAt = null;

    if (path == null || path.isEmpty) return null;

    Uint8List? bytes;
    if (!kIsWeb && File(path).existsSync()) {
      bytes = await File(path).readAsBytes();
    }

    return processAudioBytes(
      bytes: bytes,
      filePath: path,
      fileName: p.basename(path),
      durationSeconds: elapsedSeconds,
      recordedFromMic: true,
    );
  }

  Future<void> cancelRecording() async {
    try {
      await _recorder?.cancel();
    } catch (_) {}
    _recordingStartedAt = null;
  }

  Future<void> dispose() async {
    try {
      await _recorder?.dispose();
    } catch (_) {}
    _recorder = null;
  }

  Future<ExtractedArtifact> processAudioBytes({
    Uint8List? bytes,
    String? filePath,
    required String fileName,
    int? durationSeconds,
    bool recordedFromMic = false,
  }) async {
    Uint8List? effectiveBytes = bytes;
    if (effectiveBytes == null &&
        !kIsWeb &&
        filePath != null &&
        File(filePath).existsSync()) {
      final stat = await File(filePath).stat();
      if (stat.size <= 20 * 1024 * 1024) {
        effectiveBytes = await File(filePath).readAsBytes();
      }
    }

    final sha256Hex =
        effectiveBytes != null ? sha256.convert(effectiveBytes).toString() : null;
    final ext = p.extension(fileName).replaceAll('.', '').toLowerCase();
    final format = ext.isEmpty ? 'm4a' : ext;

    return ExtractedArtifact(
      primaryFilePath: filePath,
      fileName: fileName,
      mimeType: 'audio/$format',
      fileSizeBytes: effectiveBytes?.length,
      sha256Hex: sha256Hex,
      audioMetadata: AudioClipMetadata(
        filePath: filePath,
        bytes: effectiveBytes,
        format: format,
        durationSeconds: durationSeconds,
        recordedFromMic: recordedFromMic,
      ),
    );
  }
}
