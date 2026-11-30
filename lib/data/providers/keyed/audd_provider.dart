import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../../core/network/dio_client.dart';
import '../../../../domain/interfaces/search_provider.dart';
import '../../../../domain/models/provider_result.dart';
import '../../../../domain/models/provider_status.dart';
import '../../../../domain/models/search_modality.dart';
import '../../../../domain/models/search_request.dart';

class AuddProvider implements SearchProvider {
  final DioClient _client;

  AuddProvider(this._client);

  @override
  String get id => 'audd';

  @override
  String get name => 'AudD Audio ID';

  @override
  bool get requiresApiKey => true;

  @override
  Set<SearchModality> get supportedModalities => const {
        SearchModality.audio,
        SearchModality.description,
      };

  @override
  double get trustWeight => 1.4;

  @override
  bool get supportsFastSweep => true;

  @override
  Future<List<ProviderResult>> search(
    SearchRequest request, {
    String? apiKey,
    CancelToken? cancelToken,
  }) async {
    final key = apiKey?.trim() ?? '';
    if (key.isEmpty) return const [];

    final results = <ProviderResult>[];

    // 1. Acoustic fingerprint recognition on recorded/imported audio bytes
    final audioBytes = request.artifact.audioMetadata?.bytes;
    if (audioBytes != null && audioBytes.isNotEmpty) {
      final form = FormData.fromMap({
        'api_token': key,
        'return': 'apple_music,spotify',
        'file': MultipartFile.fromBytes(
          audioBytes,
          filename: request.artifact.fileName ?? 'clip.m4a',
        ),
      });
      final resp = await _client.dio.post<dynamic>(
        'https://api.audd.io/',
        data: form,
        cancelToken: cancelToken,
      );
      final map = resp.data is Map
          ? Map<String, dynamic>.from(resp.data as Map)
          : jsonDecode(resp.data.toString()) as Map<String, dynamic>;
      final match = map['result'];
      if (match is Map) {
        final artist = (match['artist'] as String? ?? '').trim();
        final title = (match['title'] as String? ?? '').trim();
        final album = (match['album'] as String? ?? '').trim();
        final songLink = (match['song_link'] as String? ?? '').trim();
        final timecode = match['timecode'] as String?;
        final spotifyImages =
            ((match['spotify'] as Map?)?['album'] as Map?)?['images'] as List?;
        final thumb = (spotifyImages != null && spotifyImages.isNotEmpty)
            ? (spotifyImages.first as Map)['url'] as String?
            : null;

        if (title.isNotEmpty) {
          results.add(
            ProviderResult(
              providerId: id,
              providerName: name,
              title: artist.isNotEmpty ? '$artist — $title' : title,
              url: songLink.isNotEmpty
                  ? songLink
                  : 'https://www.google.com/search?q=${Uri.encodeQueryComponent('$artist $title')}',
              thumbnailUrl: thumb,
              snippet: [
                'Exact Audio Fingerprint Match',
                if (album.isNotEmpty) 'Album: $album',
                if (timecode != null) 'Matched at $timecode',
              ].join(' · '),
              category: ResultCategory.audioTrack,
              rank: 1,
              providerConfidence: 0.98,
              authorOrCreator: artist.isEmpty ? null : artist,
              publishedDate: match['release_date'] as String?,
            ),
          );
        }
      }
    }

    // 2. Lyric / Song clue search when user typed lyrics or music description
    final query = request.primaryQuery;
    if (query.isNotEmpty &&
        (request.modality == SearchModality.audio ||
            request.artifact.searchPlan?.detectedIntent == 'music_audio')) {
      final resp = await _client.dio.get<dynamic>(
        'https://api.audd.io/findLyrics/',
        queryParameters: {'q': query, 'api_token': key},
        cancelToken: cancelToken,
      );
      final map = resp.data is Map
          ? Map<String, dynamic>.from(resp.data as Map)
          : jsonDecode(resp.data.toString()) as Map<String, dynamic>;
      final list = map['result'] as List? ?? const [];
      for (final raw in list.take(6)) {
        final item = Map<String, dynamic>.from(raw as Map);
        final title = (item['full_title'] ?? item['title'] ?? '').toString().trim();
        if (title.isEmpty) continue;
        String? url;
        final mediaRaw = item['media'];
        if (mediaRaw is String && mediaRaw.isNotEmpty) {
          try {
            final mediaList = jsonDecode(mediaRaw) as List;
            if (mediaList.isNotEmpty) {
              url = (mediaList.first as Map)['url'] as String?;
            }
          } catch (_) {}
        }
        url ??=
            'https://www.google.com/search?q=${Uri.encodeQueryComponent('$title lyrics')}';

        final lyrics = (item['lyrics'] as String? ?? '')
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();

        results.add(
          ProviderResult(
            providerId: id,
            providerName: name,
            title: title,
            url: url,
            snippet: lyrics.length > 200
                ? '${lyrics.substring(0, 200)}…'
                : lyrics,
            category: ResultCategory.audioTrack,
            rank: results.length + 1,
            authorOrCreator: item['artist'] as String?,
          ),
        );
      }
    }

    return results;
  }

  @override
  Future<ProviderPingResult> testConnection({String? apiKey}) async {
    final key = apiKey?.trim() ?? '';
    if (key.isEmpty) {
      return const ProviderPingResult(
        success: false,
        latencyMs: 0,
        message: 'Paste your free AudD `api_token` first.',
      );
    }
    final sw = Stopwatch()..start();
    try {
      final resp = await _client.dio.get<dynamic>(
        'https://api.audd.io/findLyrics/',
        queryParameters: {'q': 'around the world', 'api_token': key},
      );
      sw.stop();
      final map = resp.data is Map
          ? Map<String, dynamic>.from(resp.data as Map)
          : <String, dynamic>{};
      if (map['status'] == 'error') {
        final err = (map['error'] as Map?)?['error_message']?.toString() ??
            'AudD token error';
        return ProviderPingResult(
          success: false,
          latencyMs: sw.elapsedMilliseconds,
          message: err,
        );
      }
      return ProviderPingResult(
        success: true,
        latencyMs: sw.elapsedMilliseconds,
        message: 'AudD Audio Recognition verified (${sw.elapsedMilliseconds}ms)',
      );
    } catch (e) {
      sw.stop();
      return ProviderPingResult(
        success: false,
        latencyMs: sw.elapsedMilliseconds,
        message: DioClient.mapError(e).message,
      );
    }
  }
}
