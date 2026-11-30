import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../../core/network/dio_client.dart';
import '../../../../domain/interfaces/search_provider.dart';
import '../../../../domain/models/provider_result.dart';
import '../../../../domain/models/provider_status.dart';
import '../../../../domain/models/search_modality.dart';
import '../../../../domain/models/search_request.dart';

class OpenAlexProvider implements SearchProvider {
  final DioClient _client;

  OpenAlexProvider(this._client);

  @override
  String get id => 'openalex';

  @override
  String get name => 'OpenAlex';

  @override
  bool get requiresApiKey => false;

  @override
  Set<SearchModality> get supportedModalities => const {
        SearchModality.pdf,
        SearchModality.document,
        SearchModality.description,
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
    final results = <ProviderResult>[];
    final politeEmail = (apiKey != null && apiKey.contains('@'))
        ? apiKey.trim()
        : null;

    final dois = <String>{
      ...?request.artifact.documentMetadata?.dois,
      ...?request.artifact.textOsint?.dois,
    };

    // 1. Exact DOI resolution first
    for (final doi in dois.take(2)) {
      try {
        final resp = await _client.dio.get<dynamic>(
          'https://api.openalex.org/works/https://doi.org/$doi',
          queryParameters: {
            'mailto': ?politeEmail,
          },
          cancelToken: cancelToken,
        );
        final work = resp.data is Map
            ? Map<String, dynamic>.from(resp.data as Map)
            : jsonDecode(resp.data.toString()) as Map<String, dynamic>;
        final parsed = _parseWork(work, rank: results.length + 1, exactDoi: true);
        if (parsed != null) results.add(parsed);
      } catch (_) {}
    }

    // 2. Full scholarly search
    final query = request.primaryQuery;
    if (query.isNotEmpty) {
      final resp = await _client.dio.get<dynamic>(
        'https://api.openalex.org/works',
        queryParameters: {
          'search': query,
          'per-page': request.depth == SearchDepth.deepDive ? 10 : 6,
          'mailto': ?politeEmail,
        },
        cancelToken: cancelToken,
      );
      final map = resp.data is Map
          ? Map<String, dynamic>.from(resp.data as Map)
          : jsonDecode(resp.data.toString()) as Map<String, dynamic>;
      final items = map['results'] as List? ?? const [];
      for (final raw in items) {
        final work = Map<String, dynamic>.from(raw as Map);
        final parsed = _parseWork(work, rank: results.length + 1);
        if (parsed != null) results.add(parsed);
      }
    }

    return results;
  }

  ProviderResult? _parseWork(
    Map<String, dynamic> work, {
    required int rank,
    bool exactDoi = false,
  }) {
    final title =
        ((work['display_name'] ?? work['title']) as String? ?? '').trim();
    if (title.isEmpty) return null;

    final primaryLoc = work['primary_location'] as Map?;
    final oa = work['open_access'] as Map?;
    final rawDoi = (work['doi'] as String?)?.replaceFirst('https://doi.org/', '');

    final url = (oa?['oa_url'] as String?) ??
        (primaryLoc?['pdf_url'] as String?) ??
        (primaryLoc?['landing_page_url'] as String?) ??
        (work['doi'] as String?) ??
        (work['id'] as String?) ??
        '';
    if (url.isEmpty) return null;

    final authorships = work['authorships'] as List? ?? const [];
    final authors = authorships
        .take(3)
        .map((a) => ((a as Map)['author'] as Map?)?['display_name'] as String?)
        .whereType<String>()
        .toList();

    final pubYear = work['publication_year']?.toString();
    final citedBy = (work['cited_by_count'] as int?) ?? 0;
    final abstractText =
        _reconstructAbstract(work['abstract_inverted_index'] as Map?);

    final snippetParts = <String>[
      if (authors.isNotEmpty) authors.join(', '),
      if (pubYear != null) '($pubYear)',
      'Cited by $citedBy',
      if (abstractText.isNotEmpty) abstractText,
    ];

    return ProviderResult(
      providerId: id,
      providerName: name,
      title: title,
      url: url,
      snippet: snippetParts.join(' · '),
      category: ResultCategory.pdfPaper,
      rank: rank,
      providerConfidence: exactDoi ? 0.99 : null,
      doi: rawDoi,
      authorOrCreator: authors.isEmpty ? null : authors.join(', '),
      publishedDate: pubYear,
      extraMetadata: {'citations': citedBy},
    );
  }

  String _reconstructAbstract(Map<dynamic, dynamic>? inverted) {
    if (inverted == null || inverted.isEmpty) return '';
    final posMap = <int, String>{};
    int maxPos = 0;
    inverted.forEach((word, positions) {
      if (positions is List) {
        for (final pos in positions) {
          if (pos is int && pos < 65) {
            posMap[pos] = word.toString();
            if (pos > maxPos) maxPos = pos;
          }
        }
      }
    });
    if (posMap.isEmpty) return '';
    final words = <String>[];
    for (int i = 0; i <= maxPos; i++) {
      final w = posMap[i];
      if (w != null) words.add(w);
    }
    return words.join(' ');
  }

  @override
  Future<ProviderPingResult> testConnection({String? apiKey}) async {
    final sw = Stopwatch()..start();
    try {
      await _client.dio.get<dynamic>(
        'https://api.openalex.org/works',
        queryParameters: {'search': 'neural', 'per-page': 1},
      );
      sw.stop();
      return ProviderPingResult(
        success: true,
        latencyMs: sw.elapsedMilliseconds,
        message: 'OpenAlex Scholarly Graph active (${sw.elapsedMilliseconds}ms)',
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
