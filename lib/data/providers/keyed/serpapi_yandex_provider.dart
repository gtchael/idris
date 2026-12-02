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
    final seenUrls = <String>{};

    // 1. Extract Yandex visual tags (`image_tags` / `tags` — often name the film/show/actor)
    final tags = <String>[];
    final rawTags = [
      ...(map['image_tags'] as List? ?? const []),
      ...(map['tags'] as List? ?? const []),
    ];
    for (final t in rawTags.take(12)) {
      if (t is Map) {
        final label = (t['text'] ?? t['name'] ?? t['title'] ?? '').toString().trim();
        if (label.isNotEmpty && !tags.contains(label)) tags.add(label);
      } else if (t is String && t.trim().isNotEmpty && !tags.contains(t.trim())) {
        tags.add(t.trim());
      }
    }

    // 2. Parse image_results, pages_including, and similar_images
    final combinedLists = <List>[
      map['image_results'] as List? ?? const [],
      map['pages_including'] as List? ?? const [],
      map['similar_images'] as List? ?? const [],
    ];

    for (final list in combinedLists) {
      for (final raw in list.take(10)) {
        if (raw is! Map) continue;
        final item = Map<String, dynamic>.from(raw);
        final link = (item['link'] as String? ??
                item['original'] as String? ??
                '')
            .trim();
        final title = (item['title'] as String? ??
                item['domain'] as String? ??
                (tags.isNotEmpty ? tags.first : ''))
            .trim();
        if (link.isEmpty || title.isEmpty || !seenUrls.add(link)) continue;

        final thumbField = item['thumbnail'];
        final thumbUrl = thumbField is Map
            ? thumbField['link'] as String?
            : thumbField as String?;

        final snippetParts = <String>[
          if (tags.isNotEmpty) 'Yandex tags: ${tags.take(4).join(', ')}',
          (item['snippet'] ?? item['source'] ?? 'Yandex reverse visual match')
              .toString(),
        ];

        results.add(
          ProviderResult(
            providerId: id,
            providerName: name,
            title: title,
            url: link,
            snippet: snippetParts.join(' · '),
            thumbnailUrl: thumbUrl,
            category: ResultCategory.visualMedia,
            rank: results.length + 1,
            providerConfidence: results.length < 3 ? 0.88 : 0.78,
            extraMetadata: {
              if (tags.isNotEmpty) 'visual_entities': tags,
            },
          ),
        );
        if (results.length >= 12) break;
      }
      if (results.length >= 12) break;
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
