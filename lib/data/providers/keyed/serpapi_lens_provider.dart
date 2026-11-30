import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../../core/network/dio_client.dart';
import '../../../../domain/interfaces/search_provider.dart';
import '../../../../domain/models/provider_result.dart';
import '../../../../domain/models/provider_status.dart';
import '../../../../domain/models/search_modality.dart';
import '../../../../domain/models/search_request.dart';

class SerpApiLensProvider implements SearchProvider {
  final DioClient _client;

  SerpApiLensProvider(this._client);

  @override
  String get id => 'serpapi_lens';

  @override
  String get name => 'Google Lens (SerpApi)';

  @override
  bool get requiresApiKey => true;

  @override
  Set<SearchModality> get supportedModalities => const {
        SearchModality.image,
        SearchModality.video,
      };

  @override
  double get trustWeight => 1.35;

  @override
  bool get supportsFastSweep => true;

  @override
  Future<List<ProviderResult>> search(
    SearchRequest request, {
    String? apiKey,
    CancelToken? cancelToken,
  }) async {
    final key = apiKey?.trim() ?? '';
    final imageUrl = request.effectiveImageUrl;
    if (key.isEmpty || imageUrl == null || imageUrl.isEmpty) {
      return const [];
    }

    final resp = await _client.dio.get<dynamic>(
      'https://serpapi.com/search.json',
      queryParameters: {
        'engine': 'google_lens',
        'url': imageUrl,
        'api_key': key,
      },
      cancelToken: cancelToken,
    );

    final map = resp.data is Map
        ? Map<String, dynamic>.from(resp.data as Map)
        : jsonDecode(resp.data.toString()) as Map<String, dynamic>;

    final results = <ProviderResult>[];

    final kg = map['knowledge_graph'] as List? ?? const [];
    for (final raw in kg.take(2)) {
      final item = Map<String, dynamic>.from(raw as Map);
      final link = (item['link'] as String? ?? '').trim();
      final title = (item['title'] as String? ?? '').trim();
      if (link.isEmpty || title.isEmpty) continue;
      results.add(
        ProviderResult(
          providerId: id,
          providerName: name,
          title: '$title (Visual Entity Match)',
          url: link,
          snippet: (item['subtitle'] as String? ?? 'Google Lens entity match'),
          thumbnailUrl: item['thumbnail'] as String?,
          category: ResultCategory.visualMedia,
          rank: results.length + 1,
          providerConfidence: 0.94,
        ),
      );
    }

    final visualMatches = map['visual_matches'] as List? ?? const [];
    for (final raw in visualMatches.take(10)) {
      final item = Map<String, dynamic>.from(raw as Map);
      final link = (item['link'] as String? ?? '').trim();
      final title = (item['title'] as String? ?? '').trim();
      if (link.isEmpty || title.isEmpty) continue;
      final source = item['source'] as String? ?? 'Web';
      results.add(
        ProviderResult(
          providerId: id,
          providerName: name,
          title: title,
          url: link,
          snippet: 'Google Lens visual match via $source',
          thumbnailUrl: item['thumbnail'] as String?,
          category: ResultCategory.visualMedia,
          rank: results.length + 1,
        ),
      );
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
        message: 'Paste your free SerpApi key first.',
      );
    }
    final sw = Stopwatch()..start();
    try {
      final resp = await _client.dio.get<dynamic>(
        'https://serpapi.com/account.json',
        queryParameters: {'api_key': key},
      );
      sw.stop();
      final map = resp.data is Map
          ? Map<String, dynamic>.from(resp.data as Map)
          : <String, dynamic>{};
      final left = map['total_searches_left'] ?? '?';
      return ProviderPingResult(
        success: true,
        latencyMs: sw.elapsedMilliseconds,
        message: 'SerpApi verified · $left searches remaining (${sw.elapsedMilliseconds}ms)',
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
