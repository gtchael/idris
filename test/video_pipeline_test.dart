import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:idris/core/network/image_relay_service.dart';
import 'package:idris/domain/models/extracted_artifact.dart';
import 'package:idris/domain/models/search_modality.dart';
import 'package:idris/domain/models/search_request.dart';

void main() {
  group('Video reverse-search pipeline safeguards', () {
    test('ImageRelayService normalizes video filenames to .jpg for visual engines', () {
      expect(
        ImageRelayService.normalizeImageFileName('trailer_clip.mp4'),
        'trailer_clip_frame.jpg',
      );
      expect(
        ImageRelayService.normalizeImageFileName('Scene 01.MOV'),
        'Scene_01_frame.jpg',
      );
      expect(
        ImageRelayService.normalizeImageFileName('capture.webm'),
        'capture_frame.jpg',
      );
      expect(
        ImageRelayService.normalizeImageFileName('23HUNGER-articleLarge.avif'),
        '23HUNGER-articleLarge_frame.jpg',
      );
      expect(
        ImageRelayService.normalizeImageFileName('poster.jpg'),
        'poster.jpg',
      );
      expect(
        ImageRelayService.normalizeImageFileName('frame.png'),
        'frame.png',
      );
      expect(
        ImageRelayService.normalizeImageFileName(''),
        'query.jpg',
      );
    });

    test('SearchRequest.effectiveImageBytes resolves selected video keyframe and falls back safely', () {
      final frame0 = Uint8List.fromList([1, 2, 3]);
      final frame1 = Uint8List.fromList([4, 5, 6]);

      final reqSelectedSecond = SearchRequest(
        id: 'vid-1',
        modality: SearchModality.video,
        depth: SearchDepth.deepDive,
        rawQuery: '',
        createdAt: DateTime(2026),
        artifact: ExtractedArtifact(
          fileName: 'clip.mp4',
          primaryBytes: frame0,
          keyframes: [
            VideoKeyframe(index: 0, timestampMs: 500, bytes: frame0, selected: false),
            VideoKeyframe(index: 1, timestampMs: 2500, bytes: frame1, selected: true),
          ],
        ),
      );
      expect(reqSelectedSecond.effectiveImageBytes, frame1);
      expect(reqSelectedSecond.artifact.hasAnyAttachment, isTrue);

      // Even if user unchecks every frame, fallback still supplies valid bytes
      final reqNoneSelected = SearchRequest(
        id: 'vid-2',
        modality: SearchModality.video,
        depth: SearchDepth.fastSweep,
        rawQuery: '',
        createdAt: DateTime(2026),
        artifact: ExtractedArtifact(
          fileName: 'clip.mp4',
          primaryBytes: frame0,
          keyframes: [
            VideoKeyframe(index: 0, timestampMs: 500, bytes: frame0, selected: false),
          ],
        ),
      );
      expect(reqNoneSelected.effectiveImageBytes, frame0);
    });
  });
}
