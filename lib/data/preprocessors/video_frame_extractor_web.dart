import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'video_frame_extractor.dart';

String _guessVideoMime(String? fileName) {
  final lower = (fileName ?? '').toLowerCase();
  if (lower.endsWith('.webm')) return 'video/webm';
  if (lower.endsWith('.mov')) return 'video/quicktime';
  if (lower.endsWith('.ogg') || lower.endsWith('.ogv')) return 'video/ogg';
  if (lower.endsWith('.mkv')) return 'video/x-matroska';
  if (lower.endsWith('.avi')) return 'video/x-msvideo';
  if (lower.endsWith('.m4v')) return 'video/x-m4v';
  return 'video/mp4';
}

/// Web implementation: decodes the video using an offscreen HTML5 `<video>`
/// element and captures evenly spaced keyframes onto an HTML5 `<canvas>`.
Future<List<RawVideoFrame>> extractVideoFramesImpl({
  required String? filePath,
  required Uint8List? rawBytes,
  required String? fileName,
}) async {
  if (rawBytes == null || rawBytes.isEmpty) {
    return const [];
  }

  final mime = _guessVideoMime(fileName);
  final blobParts = <JSAny>[rawBytes.toJS].toJS;
  final blob = web.Blob(blobParts, web.BlobPropertyBag(type: mime));
  final objectUrl = web.URL.createObjectURL(blob);

  final video = web.HTMLVideoElement()
    ..src = objectUrl
    ..muted = true
    ..playsInline = true
    ..preload = 'auto';

  try {
    // Wait for metadata + first decodable frame
    final ready = Completer<void>();
    void completeReady(web.Event _) {
      if (!ready.isCompleted) ready.complete();
    }

    void failReady(web.Event _) {
      if (!ready.isCompleted) {
        ready.completeError(StateError('Browser could not decode this video format.'));
      }
    }

    video.addEventListener('loadeddata', completeReady.toJS);
    video.addEventListener('canplay', completeReady.toJS);
    video.addEventListener('error', failReady.toJS);
    video.load();

    await ready.future.timeout(const Duration(seconds: 12));

    final videoW = video.videoWidth;
    final videoH = video.videoHeight;
    if (videoW <= 0 || videoH <= 0) {
      return const [];
    }

    // Preserve aspect ratio within 640x360
    const double maxW = 640.0;
    const double maxH = 360.0;
    final scale = (maxW / videoW) < (maxH / videoH)
        ? (maxW / videoW)
        : (maxH / videoH);
    final targetW = (videoW * (scale < 1.0 ? scale : 1.0)).round().clamp(1, 640);
    final targetH = (videoH * (scale < 1.0 ? scale : 1.0)).round().clamp(1, 360);

    final canvas = web.HTMLCanvasElement()
      ..width = targetW
      ..height = targetH;
    final ctx = canvas.getContext('2d') as web.CanvasRenderingContext2D?;
    if (ctx == null) return const [];

    final duration = video.duration;
    final List<double> targetsSec;
    if (duration.isFinite && duration > 1.5) {
      targetsSec = [
        duration * 0.08,
        duration * 0.27,
        duration * 0.46,
        duration * 0.65,
        duration * 0.84,
      ];
    } else if (duration.isFinite && duration > 0.2) {
      targetsSec = [
        0.05,
        (duration * 0.5).clamp(0.05, duration - 0.05),
        (duration * 0.85).clamp(0.05, duration - 0.05),
      ];
    } else {
      targetsSec = [0.0];
    }

    final frames = <RawVideoFrame>[];
    for (final sec in targetsSec) {
      try {
        if ((video.currentTime - sec).abs() > 0.04) {
          final seeked = Completer<void>();
          void onSeeked(web.Event _) {
            if (!seeked.isCompleted) seeked.complete();
          }

          video.addEventListener('seeked', onSeeked.toJS);
          video.currentTime = sec;
          try {
            await seeked.future.timeout(const Duration(seconds: 4));
          } finally {
            video.removeEventListener('seeked', onSeeked.toJS);
          }
        }

        ctx.drawImage(video, 0, 0, targetW, targetH);
        final dataUrl = canvas.toDataURL('image/jpeg', 0.85.toJS);
        final commaIdx = dataUrl.indexOf(',');
        if (commaIdx <= 0) continue;
        final jpegBytes = base64Decode(dataUrl.substring(commaIdx + 1));
        if (jpegBytes.isEmpty) continue;

        frames.add(
          RawVideoFrame(
            timestampMs: (sec * 1000).round(),
            bytes: Uint8List.fromList(jpegBytes),
          ),
        );
      } catch (_) {
        // Continue trying remaining timestamps
      }
    }

    return frames;
  } finally {
    video.pause();
    video.removeAttribute('src');
    video.load();
    web.URL.revokeObjectURL(objectUrl);
  }
}
