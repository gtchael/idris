import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../../core/network/dio_client.dart';
import '../../../../domain/interfaces/search_provider.dart';
import '../../../../domain/models/provider_result.dart';
import '../../../../domain/models/provider_status.dart';
import '../../../../domain/models/search_modality.dart';
import '../../../../domain/models/search_request.dart';

class FirecrawlProvider implements SearchProvider {
  final DioClient _client;

  FirecrawlProvider(this._client);

  @override
  String get id => 'firecrawl';

  @override
  String get name => 'Firecrawl';

  @override
  bool get requiresApiKey => true;

  @override
  Set<SearchModality> get supportedModalities => const {
        SearchModality.exactText,
        SearchModality.description,
      };

  @override
  double get trustWeight => 1.2;

  @override
  bool get supportsFastSweep => false;

  @override
  Future<List<ProviderResult>> search(
    SearchRequest request, {
    String? apiKey,
    CancelToken? cancelToken,
  }) async {
    final key = apiKey?.trim() ?? '';
    if (key.isEmpty) return const [];

    final headers = {'Authorization': 'Bearer $key'};
    final detectedUrls = request.artifact.textOsint?.detectedUrls ?? const [];

    // 1. Deep URL Markdown extraction when OSINT URL is pasted
    if (detectedUrls.isNotEmpty) {
      final targetUrl = detectedUrls.first;
      final resp = await _client.dio.post<dynamic>(
        'https://api.firecrawl.dev/v1/scrape',
        data: {
          'url': targetUrl,
          'formats': ['markdown'],
        },
        options: Options(headers: headers),
        cancelToken: cancelToken,
      );
      final map = resp.data is Map
          ? Map<String, dynamic>.from(resp.data as Map)
          : jsonDecode(resp.data.toString()) as Map<String, dynamic>;
      final data = map['data'] as Map? ?? const {};
      final meta = data['metadata'] as Map? ?? const {};
      final md = (data['markdown'] as String? ?? '')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();

      return [
        ProviderResult(
          providerId: id,
          providerName: name,
          title: (meta['title'] as String? ?? targetUrl).trim(),
          url: targetUrl,
          thumbnailUrl: meta['ogImage'] as String?,
          snippet: md.length > 260 ? '${md.substring(0, 260)}…' : md,
          category: ResultCategory.web,
          rank: 1,
        ),
      ];
    }

    // 2. Firecrawl web search with clean markdown excerpts
    final query = request.primaryQuery;
    if (query.isEmpty) return const [];

    final resp = await _client.dio.post<dynamic>(
      'https://api.firecrawl.dev/v1/search',
      data: {'query': query, 'limit': 6},
      options: Options(headers: headers),
      cancelToken: cancelToken,
    );
    final map = resp.data is Map
        ? Map<String, dynamic>.from(resp.data as Map)
        : jsonDecode(resp.data.toString()) as Map<String, dynamic>;
    final items = map['data'] as List? ?? const [];
    final results = <ProviderResult>[];

    for (int i = 0; i < items.length; i++) {
      final item = Map<String, dynamic>.from(items[i] as Map);
      final url = (item['url'] as String? ?? '').trim();
      final title = (item['title'] as String? ?? url).trim();
      if (url.isEmpty) continue;
      final desc =
          ((item['description'] ?? item['markdown']) as String? ?? '').trim();
      results.add(
        ProviderResult(
          providerId: id,
          providerName: name,
          title: title,
          url: url,
          snippet: desc.length > 240 ? '${desc.substring(0, 240)}…' : desc,
          category: ResultCategory.web,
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
        message: 'Paste your free Firecrawl `fc-...` API key first.',
      );
    }
    final sw = Stopwatch()..start();
    try {
      await _client.dio.post<dynamic>(
        'https://api.firecrawl.dev/v1/search',
        data: {'query': 'example', 'limit': 1},
        options: Options(headers: {'Authorization': 'Bearer $key'}),
      );
      sw.stop();
      return ProviderPingResult(
        success: true,
        latencyMs: sw.elapsedMilliseconds,
        message: 'Firecrawl API verified (${sw.elapsedMilliseconds}ms)',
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
