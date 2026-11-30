import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../../core/network/dio_client.dart';
import '../../../../domain/interfaces/search_provider.dart';
import '../../../../domain/models/provider_result.dart';
import '../../../../domain/models/provider_status.dart';
import '../../../../domain/models/search_modality.dart';
import '../../../../domain/models/search_request.dart';

class HackerNewsProvider implements SearchProvider {
  final DioClient _client;

  HackerNewsProvider(this._client);

  @override
  String get id => 'hacker_news';

  @override
  String get name => 'Hacker News';

  @override
  bool get requiresApiKey => false;

  @override
  Set<SearchModality> get supportedModalities => const {
        SearchModality.description,
        SearchModality.exactText,
        SearchModality.pdf,
        SearchModality.document,
      };

  @override
  double get trustWeight => 1.05;

  @override
  bool get supportsFastSweep => true;

  @override
  Future<List<ProviderResult>> search(
    SearchRequest request, {
    String? apiKey,
    CancelToken? cancelToken,
  }) async {
    final query = request.primaryQuery;
    if (query.isEmpty) return const [];

    final resp = await _client.dio.get<dynamic>(
      'https://hn.algolia.com/api/v1/search',
      queryParameters: {
        'query': query,
        'hitsPerPage': request.depth == SearchDepth.deepDive ? 10 : 6,
      },
      cancelToken: cancelToken,
    );

    final map = resp.data is Map
        ? Map<String, dynamic>.from(resp.data as Map)
        : jsonDecode(resp.data.toString()) as Map<String, dynamic>;
    final hits = map['hits'] as List? ?? const [];
    final results = <ProviderResult>[];

    for (int i = 0; i < hits.length; i++) {
      final hit = Map<String, dynamic>.from(hits[i] as Map);
      final objectId = hit['objectID']?.toString() ?? '';
      final title =
          ((hit['title'] ?? hit['story_title']) as String? ?? '').trim();
      if (title.isEmpty && objectId.isEmpty) continue;

      final externalUrl = (hit['url'] as String?)?.trim();
      final hnDiscussionUrl = 'https://news.ycombinator.com/item?id=$objectId';
      final url = (externalUrl != null && externalUrl.isNotEmpty)
          ? externalUrl
          : hnDiscussionUrl;

      final points = hit['points'] ?? 0;
      final comments = hit['num_comments'] ?? 0;
      final storyText = ((hit['story_text'] ?? hit['comment_text']) as String? ?? '')
          .replaceAll(RegExp(r'<[^>]*>'), ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();

      results.add(
        ProviderResult(
          providerId: id,
          providerName: name,
          title: title.isNotEmpty ? title : 'HN Thread #$objectId',
          url: url,
          snippet: [
            '$points pts · $comments comments on Hacker News',
            if (storyText.isNotEmpty)
              storyText.length > 180
                  ? '${storyText.substring(0, 180)}…'
                  : storyText,
          ].join(' — '),
          category: ResultCategory.discussion,
          rank: i + 1,
          authorOrCreator: hit['author'] as String?,
          publishedDate: (hit['created_at'] as String?)?.split('T').first,
          extraMetadata: {'hnUrl': hnDiscussionUrl},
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
        'https://hn.algolia.com/api/v1/search',
        queryParameters: {'query': 'rust', 'hitsPerPage': 1},
      );
      sw.stop();
      return ProviderPingResult(
        success: true,
        latencyMs: sw.elapsedMilliseconds,
        message: 'HN Algolia Search active (${sw.elapsedMilliseconds}ms)',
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
