import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import 'dio_client.dart';

/// Ephemeral anonymous image relay service used ONLY when the user explicitly
/// enables "Ephemeral Image Relay" in the Provider Vault (or taps Web Handoff).
/// Converts local image/keyframe bytes into a short-lived public URL required by
/// URL-only reverse image endpoints (SerpApi Google Lens, SerpApi Yandex, Web Lens).
class ImageRelayService {
  final DioClient _client;

  ImageRelayService(this._client);

  /// Ensures uploaded keyframe/image bytes always carry an image extension
  /// (e.g. converts `clip.mp4` -> `clip_frame.jpg`) so Google Lens & Yandex accept the URL.
  static String normalizeImageFileName(String rawName) {
    final trimmed = rawName.trim();
    if (trimmed.isEmpty) return 'query.jpg';
    final lower = trimmed.toLowerCase();
    if (lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.png') ||
        lower.endsWith('.webp')) {
      return trimmed;
    }
    final dotIdx = trimmed.lastIndexOf('.');
    final stem = dotIdx > 0 ? trimmed.substring(0, dotIdx) : trimmed;
    final safeStem = stem.replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '_');
    return '${safeStem.isEmpty ? 'query' : safeStem}_frame.jpg';
  }

  /// Uploads [imageBytes] ephemerally and returns a direct image URL, or `null`
  /// if all relays fail.
  /// Priority:
  /// 1. Optional user-supplied free ImgBB key (`expiration=600` seconds / 10 min)
  /// 2. `uguu.se` anonymous 3-hour direct image host (works cleanly with Google Lens & Yandex)
  /// 3. `tmpfiles.org` anonymous 60-minute ephemeral upload
  /// 4. `litterbox.catbox.moe` anonymous 1-hour ephemeral upload
  /// 5. `0x0.st` anonymous ephemeral upload
  Future<String?> uploadEphemeralImage({
    required Uint8List imageBytes,
    String fileName = 'query.jpg',
    String? imgbbApiKey,
    CancelToken? cancelToken,
  }) async {
    final safeFileName = normalizeImageFileName(fileName);
    // 1. Optional ImgBB with 10-minute auto-delete
    if (imgbbApiKey != null && imgbbApiKey.trim().isNotEmpty) {
      try {
        final form = FormData.fromMap({
          'key': imgbbApiKey.trim(),
          'expiration': '600',
          'image': base64Encode(imageBytes),
        });
        final resp = await _client.dio.post<dynamic>(
          'https://api.imgbb.com/1/upload',
          data: form,
          cancelToken: cancelToken,
        );
        final map = resp.data is Map
            ? Map<String, dynamic>.from(resp.data as Map)
            : jsonDecode(resp.data.toString()) as Map<String, dynamic>;
        final data = map['data'] as Map?;
        final directUrl = (data?['url'] ?? data?['display_url']) as String?;
        if (directUrl != null && directUrl.startsWith('http')) {
          return directUrl;
        }
      } catch (_) {}
    }

    // 2. uguu.se (3-hour auto-expiring direct image host — accepted by Google Lens & Yandex)
    try {
      final form = FormData.fromMap({
        'files[]': MultipartFile.fromBytes(imageBytes, filename: safeFileName),
      });
      final resp = await _client.dio.post<dynamic>(
        'https://uguu.se/upload',
        data: form,
        cancelToken: cancelToken,
      );
      final map = resp.data is Map
          ? Map<String, dynamic>.from(resp.data as Map)
          : jsonDecode(resp.data.toString()) as Map<String, dynamic>;
      final files = map['files'] as List?;
      if (files != null && files.isNotEmpty) {
        final directUrl = ((files.first as Map)['url'] as String? ?? '').trim();
        if (directUrl.startsWith('https://')) {
          return directUrl;
        }
      }
    } catch (_) {}

    // 3. tmpfiles.org fallback (60-minute auto-expiring file host)
    try {
      final form = FormData.fromMap({
        'file': MultipartFile.fromBytes(imageBytes, filename: safeFileName),
      });
      final resp = await _client.dio.post<dynamic>(
        'https://tmpfiles.org/api/v1/upload',
        data: form,
        cancelToken: cancelToken,
      );
      final map = resp.data is Map
          ? Map<String, dynamic>.from(resp.data as Map)
          : jsonDecode(resp.data.toString()) as Map<String, dynamic>;
      final pageUrl = (map['data'] as Map?)?['url'] as String?;
      if (pageUrl != null && pageUrl.contains('tmpfiles.org/')) {
        final directUrl = pageUrl
            .replaceFirst('http://', 'https://')
            .replaceFirst('tmpfiles.org/', 'tmpfiles.org/dl/');
        return directUrl;
      }
    } catch (_) {}

    // 3. Litterbox (Catbox 1-hour ephemeral storage)
    try {
      final form = FormData.fromMap({
        'reqtype': 'fileupload',
        'time': '1h',
        'fileToUpload':
            MultipartFile.fromBytes(imageBytes, filename: safeFileName),
      });
      final resp = await _client.dio.post<String>(
        'https://litterbox.catbox.moe/resources/internals/api.php',
        data: form,
        options: Options(responseType: ResponseType.plain),
        cancelToken: cancelToken,
      );
      final text = resp.data?.trim() ?? '';
      if (text.startsWith('https://')) {
        return text;
      }
    } catch (_) {}

    // 4. 0x0.st fallback
    try {
      final form = FormData.fromMap({
        'file': MultipartFile.fromBytes(imageBytes, filename: safeFileName),
      });
      final resp = await _client.dio.post<String>(
        'https://0x0.st',
        data: form,
        options: Options(responseType: ResponseType.plain),
        cancelToken: cancelToken,
      );
      final text = resp.data?.trim() ?? '';
      if (text.startsWith('https://')) {
        return text;
      }
    } catch (_) {}

    return null;
  }
}
