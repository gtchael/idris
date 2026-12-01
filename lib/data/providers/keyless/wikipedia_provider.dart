import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../../core/network/dio_client.dart';
import '../../../../domain/interfaces/search_provider.dart';
import '../../../../domain/models/provider_result.dart';
import '../../../../domain/models/provider_status.dart';
import '../../../../domain/models/search_modality.dart';
import '../../../../domain/models/search_request.dart';

class WikipediaProvider implements SearchProvider {
  final DioClient _client;

  WikipediaProvider(this._client);

  @override
  String get id => 'wikipedia';

  @override
  String get name => 'Wikipedia';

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
  double get trustWeight => 1.15;

  @override
  bool get supportsFastSweep => true;

  @override
  Future<List<ProviderResult>> search(
    SearchRequest request, {
    String? apiKey,
    CancelToken? cancelToken,
  }) async {
    final queries = <String>[
      ...request.candidateQueries.take(2),
      request.primaryQuery,
    ].where((s) => s.trim().isNotEmpty).toSet().take(3).toList();
    if (queries.isEmpty) return const [];

    final limit = request.depth == SearchDepth.deepDive ? 8 : 5;
    final results = <ProviderResult>[];
    final seenUrls = <String>{};

    for (final q in queries) {
      final resp = await _client.dio.get<dynamic>(
        'https://en.wikipedia.org/w/api.php',
        queryParameters: {
          'action': 'query',
          'list': 'search',
          'srsearch': q,
          'srlimit': limit,
          'format': 'json',
          'origin': '*',
        },
        cancelToken: cancelToken,
      );

      final map = resp.data is Map
          ? Map<String, dynamic>.from(resp.data as Map)
          : jsonDecode(resp.data.toString()) as Map<String, dynamic>;

      final items = (map['query'] as Map?)?['search'] as List? ?? const [];

      for (int i = 0; i < items.length; i++) {
        final item = Map<String, dynamic>.from(items[i] as Map);
        final title = (item['title'] as String? ?? '').trim();
        if (title.isEmpty) continue;
        final rawSnippet = item['snippet'] as String? ?? '';
        final cleanSnippet = _stripHtml(rawSnippet);
        final slug = Uri.encodeComponent(title.replaceAll(' ', '_'));
        final url = 'https://en.wikipedia.org/wiki/$slug';
        if (!seenUrls.add(url)) continue;

        results.add(
          ProviderResult(
            providerId: id,
            providerName: name,
            title: '$title — Wikipedia',
            url: url,
            snippet: cleanSnippet,
            category: ResultCategory.web,
            rank: results.length + 1,
            publishedDate: item['timestamp'] as String?,
          ),
        );
      }
    }
    return results;
  }

  @override
  Future<ProviderPingResult> testConnection({String? apiKey}) async {
    final sw = Stopwatch()..start();
    try {
      await _client.dio.get<dynamic>(
        'https://en.wikipedia.org/w/api.php',
        queryParameters: {
          'action': 'query',
          'meta': 'siteinfo',
          'format': 'json',
          'origin': '*',
        },
      );
      sw.stop();
      return ProviderPingResult(
        success: true,
        latencyMs: sw.elapsedMilliseconds,
        message: 'Wikipedia MediaWiki API active (${sw.elapsedMilliseconds}ms)',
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

  String _stripHtml(String input) {
    return input
        .replaceAll(RegExp(r'<[^>]*>'), '')
        .replaceAll('&quot;', '"')
        .replaceAll('&amp;', '&')
        .replaceAll('&#039;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .trim();
  }
}
