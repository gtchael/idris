import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../../core/network/dio_client.dart';
import '../../../../domain/interfaces/search_provider.dart';
import '../../../../domain/models/provider_result.dart';
import '../../../../domain/models/provider_status.dart';
import '../../../../domain/models/search_modality.dart';
import '../../../../domain/models/search_request.dart';

class BraveSearchProvider implements SearchProvider {
  final DioClient _client;

  BraveSearchProvider(this._client);

  @override
  String get id => 'brave_search';

  @override
  String get name => 'Brave Search';

  @override
  bool get requiresApiKey => true;

  @override
  Set<SearchModality> get supportedModalities => const {
        SearchModality.description,
        SearchModality.image,
        SearchModality.video,
        SearchModality.pdf,
        SearchModality.document,
        SearchModality.exactText,
      };

  @override
  double get trustWeight => 1.25;

  @override
  bool get supportsFastSweep => true;

  @override
  Future<List<ProviderResult>> search(
    SearchRequest request, {
    String? apiKey,
    CancelToken? cancelToken,
  }) async {
    final key = apiKey?.trim() ?? '';
    final q = request.primaryQuery;
    if (key.isEmpty || q.isEmpty) return const [];

    final headers = {
      'X-Subscription-Token': key,
      'Accept': 'application/json',
    };

    if (request.modality == SearchModality.image) {
      final resp = await _client.dio.get<dynamic>(
        'https://api.search.brave.com/res/v1/images/search',
        queryParameters: {'q': q, 'count': 10},
        options: Options(headers: headers),
        cancelToken: cancelToken,
      );
      final map = resp.data is Map
          ? Map<String, dynamic>.from(resp.data as Map)
          : jsonDecode(resp.data.toString()) as Map<String, dynamic>;
      final list = map['results'] as List? ?? const [];
      return [
        for (int i = 0; i < list.length; i++)
          if ((list[i] as Map)['url'] != null)
            ProviderResult(
              providerId: id,
              providerName: name,
              title: ((list[i] as Map)['title'] ?? 'Brave Image Match').toString(),
              url: (list[i] as Map)['url'].toString(),
              snippet: 'Source: ${(list[i] as Map)['source'] ?? 'Brave Images'}',
              thumbnailUrl:
                  (((list[i] as Map)['thumbnail'] as Map?)?['src'])?.toString(),
              category: ResultCategory.visualMedia,
              rank: i + 1,
            ),
      ];
    }

    final resp = await _client.dio.get<dynamic>(
      'https://api.search.brave.com/res/v1/web/search',
      queryParameters: {'q': q, 'count': 10},
      options: Options(headers: headers),
      cancelToken: cancelToken,
    );

    final map = resp.data is Map
        ? Map<String, dynamic>.from(resp.data as Map)
        : jsonDecode(resp.data.toString()) as Map<String, dynamic>;
    final list = (map['web'] as Map?)?['results'] as List? ?? const [];
    final results = <ProviderResult>[];

    for (int i = 0; i < list.length; i++) {
      final item = Map<String, dynamic>.from(list[i] as Map);
      final url = (item['url'] as String? ?? '').trim();
      final title = (item['title'] as String? ?? '').trim();
      if (url.isEmpty || title.isEmpty) continue;
      final desc = (item['description'] as String? ?? '')
          .replaceAll(RegExp(r'<[^>]*>'), '')
          .trim();

      results.add(
        ProviderResult(
          providerId: id,
          providerName: name,
          title: title,
          url: url,
          snippet: desc,
          thumbnailUrl: (item['thumbnail'] as Map?)?['src'] as String?,
          category: url.toLowerCase().endsWith('.pdf')
              ? ResultCategory.pdfPaper
              : ResultCategory.web,
          rank: i + 1,
          publishedDate: item['age'] as String?,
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
        message: 'Paste your Brave Search API key first.',
      );
    }
    final sw = Stopwatch()..start();
    try {
      await _client.dio.get<dynamic>(
        'https://api.search.brave.com/res/v1/web/search',
        queryParameters: {'q': 'brave', 'count': 1},
        options: Options(headers: {'X-Subscription-Token': key}),
      );
      sw.stop();
      return ProviderPingResult(
        success: true,
        latencyMs: sw.elapsedMilliseconds,
        message: 'Brave Search API verified (${sw.elapsedMilliseconds}ms)',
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
