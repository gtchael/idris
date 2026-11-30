import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../../core/network/dio_client.dart';
import '../../../../domain/interfaces/search_provider.dart';
import '../../../../domain/models/provider_result.dart';
import '../../../../domain/models/provider_status.dart';
import '../../../../domain/models/search_modality.dart';
import '../../../../domain/models/search_request.dart';

class SerpApiYandexProvider implements SearchProvider {
  final DioClient _client;

  SerpApiYandexProvider(this._client);

  @override
  String get id => 'serpapi_yandex';

  @override
  String get name => 'Yandex Visual (SerpApi)';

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
  bool get supportsFastSweep => false;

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
        'engine': 'yandex_images',
        'url': imageUrl,
        'api_key': key,
      },
      cancelToken: cancelToken,
    );

    final map = resp.data is Map
        ? Map<String, dynamic>.from(resp.data as Map)
        : jsonDecode(resp.data.toString()) as Map<String, dynamic>;

    final results = <ProviderResult>[];
    final imageResults = map['image_results'] as List? ?? const [];

    for (int i = 0; i < imageResults.length && i < 10; i++) {
      final item = Map<String, dynamic>.from(imageResults[i] as Map);
      final link = (item['link'] as String? ?? '').trim();
      final title = (item['title'] as String? ?? '').trim();
      if (link.isEmpty || title.isEmpty) continue;

      final thumbField = item['thumbnail'];
      final thumbUrl = thumbField is Map
          ? thumbField['link'] as String?
          : thumbField as String?;

      results.add(
        ProviderResult(
          providerId: id,
          providerName: name,
          title: title,
          url: link,
          snippet: (item['snippet'] ?? item['source'] ?? 'Yandex reverse visual match')
              .toString(),
          thumbnailUrl: thumbUrl,
          category: ResultCategory.visualMedia,
          rank: i + 1,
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
        message: 'Yandex via SerpApi ready · $left left (${sw.elapsedMilliseconds}ms)',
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
