import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../../core/network/dio_client.dart';
import '../../../../domain/interfaces/search_provider.dart';
import '../../../../domain/models/provider_result.dart';
import '../../../../domain/models/provider_status.dart';
import '../../../../domain/models/search_modality.dart';
import '../../../../domain/models/search_request.dart';

/// Configurable SearXNG JSON metasearch adapter (`apiKey` stores the instance URL,
/// e.g. `http://10.0.2.2:8080` or any public JSON-enabled SearXNG instance).
class SearxngProvider implements SearchProvider {
  final DioClient _client;

  SearxngProvider(this._client);

  @override
  String get id => 'searxng';

  @override
  String get name => 'SearXNG';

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
  double get trustWeight => 1.15;

  @override
  bool get supportsFastSweep => true;

  @override
  Future<List<ProviderResult>> search(
    SearchRequest request, {
    String? apiKey,
    CancelToken? cancelToken,
  }) async {
    final baseUrl = _normalizeInstanceUrl(apiKey);
    final query = request.primaryQuery;
    if (baseUrl == null || query.isEmpty) return const [];

    final categories = switch (request.modality) {
      SearchModality.image => 'images,general',
      SearchModality.video => 'videos,general',
      SearchModality.pdf || SearchModality.document => 'science,files,general',
      _ => 'general',
    };

    final resp = await _client.dio.get<dynamic>(
      '$baseUrl/search',
      queryParameters: {
        'q': query,
        'format': 'json',
        'categories': categories,
      },
      cancelToken: cancelToken,
    );

    final map = resp.data is Map
        ? Map<String, dynamic>.from(resp.data as Map)
        : jsonDecode(resp.data.toString()) as Map<String, dynamic>;
    final list = map['results'] as List? ?? const [];
    final results = <ProviderResult>[];

    for (int i = 0; i < list.length && i < 12; i++) {
      final item = Map<String, dynamic>.from(list[i] as Map);
      final url = (item['url'] as String? ?? '').trim();
      final title = (item['title'] as String? ?? '').trim();
      if (url.isEmpty || title.isEmpty) continue;

      final thumb = (item['thumbnail'] ?? item['img_src']) as String?;
      results.add(
        ProviderResult(
          providerId: id,
          providerName: name,
          title: title,
          url: url,
          snippet: (item['content'] as String? ?? '').trim(),
          thumbnailUrl: thumb,
          category: request.modality == SearchModality.image
              ? ResultCategory.visualMedia
              : ResultCategory.web,
          rank: i + 1,
          publishedDate: item['publishedDate'] as String?,
        ),
      );
    }

    return results;
  }

  String? _normalizeInstanceUrl(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    var clean = raw.trim();
    if (!clean.startsWith('http://') && !clean.startsWith('https://')) {
      clean = 'https://$clean';
    }
    if (clean.endsWith('/')) {
      clean = clean.substring(0, clean.length - 1);
    }
    if (clean.endsWith('/search')) {
      clean = clean.substring(0, clean.length - 7);
    }
    return clean;
  }

  @override
  Future<ProviderPingResult> testConnection({String? apiKey}) async {
    final baseUrl = _normalizeInstanceUrl(apiKey);
    if (baseUrl == null) {
      return const ProviderPingResult(
        success: false,
        latencyMs: 0,
        message: 'Enter your SearXNG instance URL (e.g. http://10.0.2.2:8080).',
      );
    }
    final sw = Stopwatch()..start();
    try {
      await _client.dio.get<dynamic>(
        '$baseUrl/search',
        queryParameters: {'q': 'test', 'format': 'json'},
      );
      sw.stop();
      return ProviderPingResult(
        success: true,
        latencyMs: sw.elapsedMilliseconds,
        message: 'SearXNG JSON endpoint verified (${sw.elapsedMilliseconds}ms)',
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
