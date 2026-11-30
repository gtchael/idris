import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../../core/network/dio_client.dart';
import '../../../../domain/interfaces/search_provider.dart';
import '../../../../domain/models/provider_result.dart';
import '../../../../domain/models/provider_status.dart';
import '../../../../domain/models/search_modality.dart';
import '../../../../domain/models/search_request.dart';

class SemanticScholarProvider implements SearchProvider {
  final DioClient _client;

  SemanticScholarProvider(this._client);

  @override
  String get id => 'semantic_scholar';

  @override
  String get name => 'Semantic Scholar';

  @override
  bool get requiresApiKey => true;

  @override
  Set<SearchModality> get supportedModalities => const {
        SearchModality.pdf,
        SearchModality.document,
        SearchModality.description,
        SearchModality.exactText,
      };

  @override
  double get trustWeight => 1.3;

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

    final headers = {'x-api-key': key};
    final results = <ProviderResult>[];

    final dois = <String>{
      ...?request.artifact.documentMetadata?.dois,
      ...?request.artifact.textOsint?.dois,
    };

    for (final doi in dois.take(2)) {
      try {
        final resp = await _client.dio.get<dynamic>(
          'https://api.semanticscholar.org/graph/v1/paper/DOI:$doi',
          queryParameters: const {
            'fields':
                'title,url,abstract,year,authors,citationCount,openAccessPdf,externalIds',
          },
          options: Options(headers: headers),
          cancelToken: cancelToken,
        );
        final map = resp.data is Map
            ? Map<String, dynamic>.from(resp.data as Map)
            : jsonDecode(resp.data.toString()) as Map<String, dynamic>;
        final hit = _parsePaper(map, rank: results.length + 1, exact: true);
        if (hit != null) results.add(hit);
      } catch (_) {}
    }

    final query = request.primaryQuery;
    if (query.isNotEmpty) {
      final resp = await _client.dio.get<dynamic>(
        'https://api.semanticscholar.org/graph/v1/paper/search',
        queryParameters: {
          'query': query,
          'limit': 8,
          'fields':
              'title,url,abstract,year,authors,citationCount,openAccessPdf,externalIds,tldr',
        },
        options: Options(headers: headers),
        cancelToken: cancelToken,
      );
      final map = resp.data is Map
          ? Map<String, dynamic>.from(resp.data as Map)
          : jsonDecode(resp.data.toString()) as Map<String, dynamic>;
      final data = map['data'] as List? ?? const [];
      for (final raw in data) {
        final hit = _parsePaper(
          Map<String, dynamic>.from(raw as Map),
          rank: results.length + 1,
        );
        if (hit != null) results.add(hit);
      }
    }

    return results;
  }

  ProviderResult? _parsePaper(
    Map<String, dynamic> paper, {
    required int rank,
    bool exact = false,
  }) {
    final title = (paper['title'] as String? ?? '').trim();
    if (title.isEmpty) return null;

    final oaPdf = (paper['openAccessPdf'] as Map?)?['url'] as String?;
    final url = oaPdf ?? (paper['url'] as String? ?? '');
    if (url.isEmpty) return null;

    final authors = (paper['authors'] as List? ?? const [])
        .take(3)
        .map((a) => (a as Map)['name']?.toString())
        .whereType<String>()
        .toList();
    final tldr = (paper['tldr'] as Map?)?['text'] as String?;
    final abs = (paper['abstract'] as String? ?? '').trim();
    final summary = (tldr != null && tldr.isNotEmpty) ? tldr : abs;
    final citations = paper['citationCount'] ?? 0;
    final doi = (paper['externalIds'] as Map?)?['DOI'] as String?;

    return ProviderResult(
      providerId: id,
      providerName: name,
      title: title,
      url: url,
      snippet: [
        if (authors.isNotEmpty) authors.join(', '),
        'Citations: $citations',
        if (summary.isNotEmpty)
          summary.length > 220 ? '${summary.substring(0, 220)}…' : summary,
      ].join(' · '),
      category: ResultCategory.pdfPaper,
      rank: rank,
      providerConfidence: exact ? 0.99 : null,
      doi: doi,
      authorOrCreator: authors.isEmpty ? null : authors.join(', '),
      publishedDate: paper['year']?.toString(),
    );
  }

  @override
  Future<ProviderPingResult> testConnection({String? apiKey}) async {
    final key = apiKey?.trim() ?? '';
    if (key.isEmpty) {
      return const ProviderPingResult(
        success: false,
        latencyMs: 0,
        message: 'Paste your Semantic Scholar API key first.',
      );
    }
    final sw = Stopwatch()..start();
    try {
      await _client.dio.get<dynamic>(
        'https://api.semanticscholar.org/graph/v1/paper/search',
        queryParameters: {'query': 'attention', 'limit': 1},
        options: Options(headers: {'x-api-key': key}),
      );
      sw.stop();
      return ProviderPingResult(
        success: true,
        latencyMs: sw.elapsedMilliseconds,
        message: 'Semantic Scholar API verified (${sw.elapsedMilliseconds}ms)',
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
