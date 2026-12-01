import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../../core/network/dio_client.dart';
import '../../../../domain/interfaces/search_provider.dart';
import '../../../../domain/models/provider_result.dart';
import '../../../../domain/models/provider_status.dart';
import '../../../../domain/models/search_modality.dart';
import '../../../../domain/models/search_request.dart';

class MusicBrainzProvider implements SearchProvider {
  final DioClient _client;

  MusicBrainzProvider(this._client);

  @override
  String get id => 'musicbrainz';

  @override
  String get name => 'MusicBrainz';

  @override
  bool get requiresApiKey => false;

  @override
  Set<SearchModality> get supportedModalities => const {
        SearchModality.audio,
        SearchModality.description,
        SearchModality.exactText,
      };

  @override
  double get trustWeight => 1.1;

  @override
  bool get supportsFastSweep => false;

  @override
  Future<List<ProviderResult>> search(
    SearchRequest request, {
    String? apiKey,
    CancelToken? cancelToken,
  }) async {
    // Only query MusicBrainz on Description searches when music intent is detected
    if (request.modality == SearchModality.description &&
        request.artifact.searchPlan?.detectedIntent != 'music_audio') {
      return const [];
    }

    final query = request.candidateQueries.isNotEmpty
        ? request.candidateQueries.first
        : request.primaryQuery;
    if (query.isEmpty || query.startsWith('http')) return const [];

    final resp = await _client.dio.get<dynamic>(
      'https://musicbrainz.org/ws/2/recording/',
      queryParameters: {
        'query': query,
        'fmt': 'json',
        'limit': 8,
      },
      cancelToken: cancelToken,
    );

    final map = resp.data is Map
        ? Map<String, dynamic>.from(resp.data as Map)
        : jsonDecode(resp.data.toString()) as Map<String, dynamic>;
    final recordings = map['recordings'] as List? ?? const [];
    final results = <ProviderResult>[];

    for (int i = 0; i < recordings.length; i++) {
      final rec = Map<String, dynamic>.from(recordings[i] as Map);
      final recId = (rec['id'] as String? ?? '').trim();
      final title = (rec['title'] as String? ?? '').trim();
      if (recId.isEmpty || title.isEmpty) continue;

      final credits = rec['artist-credit'] as List? ?? const [];
      final artists = credits
          .map((c) => ((c as Map)['name'] ?? (c['artist'] as Map?)?['name'])?.toString())
          .whereType<String>()
          .where((s) => s.isNotEmpty)
          .toList();

      final releases = rec['releases'] as List? ?? const [];
      final firstRelease = releases.isNotEmpty
          ? Map<String, dynamic>.from(releases.first as Map)
          : const <String, dynamic>{};
      final album = firstRelease['title'] as String?;
      final date = firstRelease['date'] as String?;
      final score = (rec['score'] as num?)?.toDouble();

      results.add(
        ProviderResult(
          providerId: id,
          providerName: name,
          title: artists.isNotEmpty ? '${artists.join(', ')} — $title' : title,
          url: 'https://musicbrainz.org/recording/$recId',
          snippet: [
            if (album != null && album.isNotEmpty) 'Album: $album',
            if (date != null && date.isNotEmpty) 'Released: $date',
            if (score != null) 'Match score: ${score.toInt()}%',
          ].join(' · '),
          category: ResultCategory.audioTrack,
          rank: i + 1,
          providerConfidence:
              score != null ? (score / 100.0).clamp(0.0, 1.0) : null,
          authorOrCreator: artists.isEmpty ? null : artists.join(', '),
          publishedDate: date,
        ),
      );
    }

    return results;
  }

  @override
  Future<ProviderPingResult> testConnection({String? apiKey}) async {
    final sw = Stopwatch()..start();
    try {
      await _client.dio.get<dynamic>(
        'https://musicbrainz.org/ws/2/recording/',
        queryParameters: {'query': 'daft punk', 'fmt': 'json', 'limit': 1},
      );
      sw.stop();
      return ProviderPingResult(
        success: true,
        latencyMs: sw.elapsedMilliseconds,
        message: 'MusicBrainz API active (${sw.elapsedMilliseconds}ms)',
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
