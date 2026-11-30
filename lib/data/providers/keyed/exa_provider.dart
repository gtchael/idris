import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../../core/network/dio_client.dart';
import '../../../../domain/interfaces/search_provider.dart';
import '../../../../domain/models/provider_result.dart';
import '../../../../domain/models/provider_status.dart';
import '../../../../domain/models/search_modality.dart';
import '../../../../domain/models/search_request.dart';

class ExaProvider implements SearchProvider {
  final DioClient _client;

  ExaProvider(this._client);

  @override
  String get id => 'exa';

  @override
  String get name => 'Exa Neural';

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
    final query = request.rawQuery.trim().isNotEmpty
        ? request.rawQuery.trim()
        : request.primaryQuery;
    if (key.isEmpty || query.isEmpty) return const [];

    final resp = await _client.dio.post<dynamic>(
      'https://api.exa.ai/search',
      data: {
        'query': query,
        'type': 'auto',
        'numResults': 8,
        'contents': {
          'highlights': {'numSentences': 2},
        },
      },
      options: Options(headers: {'x-api-key': key}),
      cancelToken: cancelToken,
    );

    final map = resp.data is Map
        ? Map<String, dynamic>.from(resp.data as Map)
        : jsonDecode(resp.data.toString()) as Map<String, dynamic>;
    final list = map['results'] as List? ?? const [];
    final results = <ProviderResult>[];

    for (int i = 0; i < list.length; i++) {
      final item = Map<String, dynamic>.from(list[i] as Map);
      final url = (item['url'] as String? ?? '').trim();
      final title = (item['title'] as String? ?? url).trim();
      if (url.isEmpty) continue;

      final highlights = (item['highlights'] as List? ?? const [])
          .map((e) => e.toString().trim())
          .where((s) => s.isNotEmpty)
          .toList();
      final snippet = highlights.isNotEmpty
          ? highlights.join(' … ')
          : (item['text'] as String? ?? '').trim();

      results.add(
        ProviderResult(
          providerId: id,
          providerName: name,
          title: title.isEmpty ? url : title,
          url: url,
          snippet: snippet.length > 260
              ? '${snippet.substring(0, 260)}…'
              : snippet,
          thumbnailUrl: item['image'] as String?,
          category: url.toLowerCase().endsWith('.pdf')
              ? ResultCategory.pdfPaper
              : ResultCategory.web,
          rank: i + 1,
          providerConfidence:
              (item['score'] as num?)?.toDouble().clamp(0.0, 1.0),
          authorOrCreator: item['author'] as String?,
          publishedDate: (item['publishedDate'] as String?)?.split('T').first,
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
        message: 'Paste your free Exa API key first.',
      );
    }
    final sw = Stopwatch()..start();
    try {
      await _client.dio.post<dynamic>(
        'https://api.exa.ai/search',
        data: {'query': 'neural search engine', 'numResults': 1},
        options: Options(headers: {'x-api-key': key}),
      );
      sw.stop();
      return ProviderPingResult(
        success: true,
        latencyMs: sw.elapsedMilliseconds,
        message: 'Exa Neural Search verified (${sw.elapsedMilliseconds}ms)',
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
