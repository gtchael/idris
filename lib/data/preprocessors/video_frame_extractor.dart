import 'dart:typed_data';

import 'video_frame_extractor_io.dart'
    if (dart.library.js_interop) 'video_frame_extractor_web.dart' as impl;

/// Raw extracted frame bytes paired with its timestamp in milliseconds.
class RawVideoFrame {
  final int timestampMs;
  final Uint8List bytes;

  const RawVideoFrame({
    required this.timestampMs,
    required this.bytes,
  });
}

/// Platform-aware video keyframe extractor:
/// - Web: HTML5 `<video>` + `<canvas>` multi-frame seek & JPEG capture
/// - Mobile/Desktop: native platform video thumbnailer (`fc_native_video_thumbnail`)
///   with Windows no-seek handling and optional `ffmpeg` multi-frame extraction.
Future<List<RawVideoFrame>> extractPlatformVideoFrames({
  required String? filePath,
  required Uint8List? rawBytes,
  required String? fileName,
}) {
  return impl.extractVideoFramesImpl(
    filePath: filePath,
    rawBytes: rawBytes,
    fileName: fileName,
  );
}
