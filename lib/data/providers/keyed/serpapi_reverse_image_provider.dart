import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../../core/network/dio_client.dart';
import '../../../../domain/interfaces/search_provider.dart';
import '../../../../domain/models/provider_result.dart';
import '../../../../domain/models/provider_status.dart';
import '../../../../domain/models/search_modality.dart';
import '../../../../domain/models/search_request.dart';

/// Google Reverse Image Search via SerpApi (`engine=google_reverse_image`).
/// Excels at finding exact movie-still pages (IMDb, FilmGrab, MovieStillsDB,
/// Reddit, Wikipedia) and Google's "Best Guess" entity title for a frame.
class SerpApiReverseImageProvider implements SearchProvider {
  final DioClient _client;

  SerpApiReverseImageProvider(this._client);

  @override
  String get id => 'serpapi_reverse_image';

  @override
  String get name => 'Google Reverse Image (SerpApi)';

  @override
  bool get requiresApiKey => true;

  @override
  Set<SearchModality> get supportedModalities => const {
        SearchModality.image,
        SearchModality.video,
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
    final imageUrl = request.effectiveImageUrl;
    if (key.isEmpty || imageUrl == null || imageUrl.isEmpty) {
      return const [];
    }

    final resp = await _client.dio.get<dynamic>(
      'https://serpapi.com/search.json',
      queryParameters: {
        'engine': 'google_reverse_image',
        'image_url': imageUrl,
        'api_key': key,
      },
      cancelToken: cancelToken,
    );

    final map = resp.data is Map
        ? Map<String, dynamic>.from(resp.data as Map)
        : jsonDecode(resp.data.toString()) as Map<String, dynamic>;

    final entities = <String>[];
    final searchInfo = map['search_information'] as Map?;
    final bestGuess = (searchInfo?['query_displayed'] as String? ?? '').trim();
    if (bestGuess.isNotEmpty) {
      entities.add(bestGuess);
    }

    final results = <ProviderResult>[];
    final seenUrls = <String>{};

    // 1. Knowledge Graph entity (very strong for movies, TV shows, actors, landmarks)
    final kg = map['knowledge_graph'] as Map?;
    if (kg != null) {
      final title = (kg['title'] as String? ?? '').trim();
      final type = (kg['type'] as String? ?? '').trim();
      final desc = (kg['description'] as String? ?? '').trim();
      final link = (kg['source'] as Map?)?['link'] as String? ??
          (kg['website'] as String? ?? '').trim();
      if (title.isNotEmpty) {
        entities.insert(0, title);
        final resolvedUrl = link.isNotEmpty
            ? link
            : 'https://www.google.com/search?q=${Uri.encodeQueryComponent(title)}';
        if (seenUrls.add(resolvedUrl)) {
          results.add(
            ProviderResult(
              providerId: id,
              providerName: name,
              title: type.isNotEmpty ? '$title ($type)' : title,
              url: resolvedUrl,
              snippet: desc.isNotEmpty
                  ? desc
                  : 'Google Reverse Image Knowledge Graph entity match',
              category: ResultCategory.visualMedia,
              rank: results.length + 1,
              providerConfidence: 0.96,
              extraMetadata: {'visual_entities': entities},
            ),
          );
        }
      }
    }

    // 2. Pages containing the exact or closely matched image
    final imageResults = map['image_results'] as List? ?? const [];
    for (final raw in imageResults.take(10)) {
      if (raw is! Map) continue;
      final item = Map<String, dynamic>.from(raw);
      final link = (item['link'] as String? ?? '').trim();
      final title = (item['title'] as String? ?? '').trim();
      if (link.isEmpty || title.isEmpty || !seenUrls.add(link)) continue;
      final snippet = (item['snippet'] as String? ?? '').trim();
      final displayedLink = (item['displayed_link'] as String? ?? '').trim();

      results.add(
        ProviderResult(
          providerId: id,
          providerName: name,
          title: title,
          url: link,
          snippet: [
            if (bestGuess.isNotEmpty) 'Best guess: $bestGuess',
            if (snippet.isNotEmpty) snippet else if (displayedLink.isNotEmpty) displayedLink,
          ].join(' · '),
          thumbnailUrl: item['thumbnail'] as String?,
          category: ResultCategory.visualMedia,
          rank: results.length + 1,
          providerConfidence: results.length < 3 ? 0.90 : 0.80,
          extraMetadata: {
            if (entities.isNotEmpty) 'visual_entities': entities,
          },
        ),
      );
    }

    // 3. Inline similar images fallback if image_results was sparse
    if (results.length < 5) {
      final inline = map['inline_images'] as List? ?? const [];
      for (final raw in inline.take(6)) {
        if (raw is! Map) continue;
        final item = Map<String, dynamic>.from(raw);
        final link = (item['source'] as String? ?? item['link'] as String? ?? '').trim();
        final title = (item['title'] as String? ?? bestGuess).trim();
        if (link.isEmpty || !link.startsWith('http') || !seenUrls.add(link)) {
          continue;
        }
        results.add(
          ProviderResult(
            providerId: id,
            providerName: name,
            title: title.isNotEmpty ? title : 'Visual Match',
            url: link,
            snippet: bestGuess.isNotEmpty
                ? 'Google Reverse Image match · Best guess: $bestGuess'
                : 'Google Reverse Image visually similar match',
            thumbnailUrl: item['thumbnail'] as String?,
            category: ResultCategory.visualMedia,
            rank: results.length + 1,
            extraMetadata: {
              if (entities.isNotEmpty) 'visual_entities': entities,
            },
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
        message: 'Google Reverse Image ready · $left searches left (${sw.elapsedMilliseconds}ms)',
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
