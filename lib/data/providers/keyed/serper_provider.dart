import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../../core/network/dio_client.dart';
import '../../../../domain/interfaces/search_provider.dart';
import '../../../../domain/models/provider_result.dart';
import '../../../../domain/models/provider_status.dart';
import '../../../../domain/models/search_modality.dart';
import '../../../../domain/models/search_request.dart';

class SerperProvider implements SearchProvider {
  final DioClient _client;

  SerperProvider(this._client);

  @override
  String get id => 'serper';

  @override
  String get name => 'Serper.dev';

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
    final q = request.primaryQuery;
    if (key.isEmpty || q.isEmpty) return const [];

    final isImages = request.modality == SearchModality.image;
    final isScholar = request.modality == SearchModality.pdf ||
        request.modality == SearchModality.document ||
        request.artifact.searchPlan?.detectedIntent == 'paper_pdf';

    final endpoint = isImages
        ? 'https://google.serper.dev/images'
        : isScholar
            ? 'https://google.serper.dev/scholar'
            : 'https://google.serper.dev/search';

    final resp = await _client.dio.post<dynamic>(
      endpoint,
      data: {'q': q, 'num': 10},
      options: Options(headers: {'X-API-KEY': key}),
      cancelToken: cancelToken,
    );

    final map = resp.data is Map
        ? Map<String, dynamic>.from(resp.data as Map)
        : jsonDecode(resp.data.toString()) as Map<String, dynamic>;
    final results = <ProviderResult>[];

    if (isImages) {
      final images = map['images'] as List? ?? const [];
      for (int i = 0; i < images.length; i++) {
        final item = Map<String, dynamic>.from(images[i] as Map);
        final link = (item['link'] as String? ?? '').trim();
        final title = (item['title'] as String? ?? '').trim();
        if (link.isEmpty || title.isEmpty) continue;
        results.add(
          ProviderResult(
            providerId: id,
            providerName: name,
            title: title,
            url: link,
            snippet: 'Source: ${item['source'] ?? item['domain'] ?? 'Google Images'}',
            thumbnailUrl:
                (item['thumbnailUrl'] ?? item['imageUrl']) as String?,
            mediaUrl: item['imageUrl'] as String?,
            category: ResultCategory.visualMedia,
            rank: i + 1,
          ),
        );
      }
      return results;
    }

    final organic = map['organic'] as List? ?? const [];
    for (int i = 0; i < organic.length; i++) {
      final item = Map<String, dynamic>.from(organic[i] as Map);
      final link = (item['link'] as String? ?? '').trim();
      final title = (item['title'] as String? ?? '').trim();
      if (link.isEmpty || title.isEmpty) continue;
      results.add(
        ProviderResult(
          providerId: id,
          providerName: name,
          title: title,
          url: link,
          snippet: (item['snippet'] ?? item['publicationInfo'] ?? '').toString(),
          category: isScholar || link.toLowerCase().endsWith('.pdf')
              ? ResultCategory.pdfPaper
              : ResultCategory.web,
          rank: i + 1,
          publishedDate: (item['date'] ?? item['year'])?.toString(),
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
        message: 'Paste your free Serper.dev API key first.',
      );
    }
    final sw = Stopwatch()..start();
    try {
      await _client.dio.post<dynamic>(
        'https://google.serper.dev/search',
        data: {'q': 'idris', 'num': 1},
        options: Options(headers: {'X-API-KEY': key}),
      );
      sw.stop();
      return ProviderPingResult(
        success: true,
        latencyMs: sw.elapsedMilliseconds,
        message: 'Serper.dev verified (${sw.elapsedMilliseconds}ms)',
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
