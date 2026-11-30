import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../../core/network/dio_client.dart';
import '../../../../domain/interfaces/search_provider.dart';
import '../../../../domain/models/provider_result.dart';
import '../../../../domain/models/provider_status.dart';
import '../../../../domain/models/search_modality.dart';
import '../../../../domain/models/search_request.dart';

class TavilyProvider implements SearchProvider {
  final DioClient _client;

  TavilyProvider(this._client);

  @override
  String get id => 'tavily';

  @override
  String get name => 'Tavily AI';

  @override
  bool get requiresApiKey => true;

  @override
  Set<SearchModality> get supportedModalities => const {
        SearchModality.description,
        SearchModality.pdf,
        SearchModality.document,
        SearchModality.exactText,
      };

  @override
  double get trustWeight => 1.3;

  @override
  bool get supportsFastSweep => true;

  @override
  Future<List<ProviderResult>> search(
    SearchRequest request, {
    String? apiKey,
    CancelToken? cancelToken,
  }) async {
    final key = apiKey?.trim() ?? '';
    final query = request.rawQuery.trim().isNotEmpty
        ? request.rawQuery.trim()
        : request.primaryQuery;
    if (key.isEmpty || query.isEmpty) return const [];

    final resp = await _client.dio.post<dynamic>(
      'https://api.tavily.com/search',
      data: {
        'api_key': key,
        'query': query,
        'search_depth':
            request.depth == SearchDepth.deepDive ? 'advanced' : 'basic',
        'max_results': 8,
      },
      cancelToken: cancelToken,
    );

    final map = resp.data is Map
        ? Map<String, dynamic>.from(resp.data as Map)
        : jsonDecode(resp.data.toString()) as Map<String, dynamic>;
    final items = map['results'] as List? ?? const [];
    final results = <ProviderResult>[];

    for (int i = 0; i < items.length; i++) {
      final item = Map<String, dynamic>.from(items[i] as Map);
      final url = (item['url'] as String? ?? '').trim();
      final title = (item['title'] as String? ?? '').trim();
      if (url.isEmpty || title.isEmpty) continue;
      final content = (item['content'] as String? ?? '').trim();
      final score = (item['score'] as num?)?.toDouble();

      results.add(
        ProviderResult(
          providerId: id,
          providerName: name,
          title: title,
          url: url,
          snippet: content.length > 260
              ? '${content.substring(0, 260)}…'
              : content,
          category: url.toLowerCase().endsWith('.pdf')
              ? ResultCategory.pdfPaper
              : ResultCategory.web,
          rank: i + 1,
          providerConfidence: score?.clamp(0.0, 1.0),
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
        message: 'Paste your free Tavily `tvly-...` key first.',
      );
    }
    final sw = Stopwatch()..start();
    try {
      await _client.dio.post<dynamic>(
        'https://api.tavily.com/search',
        data: {
          'api_key': key,
          'query': 'open access science',
          'search_depth': 'basic',
          'max_results': 1,
        },
      );
      sw.stop();
      return ProviderPingResult(
        success: true,
        latencyMs: sw.elapsedMilliseconds,
        message: 'Tavily AI Search verified (${sw.elapsedMilliseconds}ms)',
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
