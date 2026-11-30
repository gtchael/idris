import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../../core/network/dio_client.dart';
import '../../../../domain/interfaces/search_provider.dart';
import '../../../../domain/models/provider_result.dart';
import '../../../../domain/models/provider_status.dart';
import '../../../../domain/models/search_modality.dart';
import '../../../../domain/models/search_request.dart';

class OpenverseProvider implements SearchProvider {
  final DioClient _client;

  OpenverseProvider(this._client);

  @override
  String get id => 'openverse';

  @override
  String get name => 'Openverse';

  @override
  bool get requiresApiKey => false;

  @override
  Set<SearchModality> get supportedModalities => const {
        SearchModality.image,
        SearchModality.audio,
        SearchModality.video,
        SearchModality.description,
      };

  @override
  double get trustWeight => 1.0;

  @override
  bool get supportsFastSweep => false;

  @override
  Future<List<ProviderResult>> search(
    SearchRequest request, {
    String? apiKey,
    CancelToken? cancelToken,
  }) async {
    final query = request.primaryQuery;
    if (query.isEmpty || query.startsWith('http')) return const [];

    final isAudio = request.modality == SearchModality.audio ||
        request.artifact.searchPlan?.detectedIntent == 'music_audio';
    final endpoint = isAudio
        ? 'https://api.openverse.org/v1/audio/'
        : 'https://api.openverse.org/v1/images/';

    final headers = <String, dynamic>{};
    if (apiKey != null && apiKey.trim().isNotEmpty) {
      headers['Authorization'] = 'Bearer ${apiKey.trim()}';
    }

    final resp = await _client.dio.get<dynamic>(
      endpoint,
      queryParameters: {
        'q': query,
        'page_size': 10,
      },
      options: headers.isEmpty ? null : Options(headers: headers),
      cancelToken: cancelToken,
    );

    final map = resp.data is Map
        ? Map<String, dynamic>.from(resp.data as Map)
        : jsonDecode(resp.data.toString()) as Map<String, dynamic>;
    final list = map['results'] as List? ?? const [];
    final results = <ProviderResult>[];

    for (int i = 0; i < list.length; i++) {
      final item = Map<String, dynamic>.from(list[i] as Map);
      final landingUrl =
          (item['foreign_landing_url'] ?? item['url']) as String? ?? '';
      if (landingUrl.isEmpty) continue;
      final title = (item['title'] as String?)?.trim();
      final creator = item['creator'] as String?;
      final license = (item['license'] as String?)?.toUpperCase();
      final source = item['source'] as String?;

      results.add(
        ProviderResult(
          providerId: id,
          providerName: name,
          title: (title != null && title.isNotEmpty)
              ? title
              : 'Openverse ${isAudio ? 'Audio' : 'Image'} Match',
          url: landingUrl,
          snippet: [
            if (creator != null && creator.isNotEmpty) 'Creator: $creator',
            if (source != null && source.isNotEmpty) 'Source: $source',
            if (license != null && license.isNotEmpty) 'License: CC $license',
          ].join(' · '),
          thumbnailUrl: (item['thumbnail'] ?? item['url']) as String?,
          mediaUrl: item['url'] as String?,
          category:
              isAudio ? ResultCategory.audioTrack : ResultCategory.visualMedia,
          rank: i + 1,
          authorOrCreator: creator,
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
        'https://api.openverse.org/v1/images/',
        queryParameters: {'q': 'nebula', 'page_size': 1},
      );
      sw.stop();
      return ProviderPingResult(
        success: true,
        latencyMs: sw.elapsedMilliseconds,
        message: 'Openverse API active (${sw.elapsedMilliseconds}ms)',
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
