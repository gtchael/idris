import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../../core/network/dio_client.dart';
import '../../../../domain/interfaces/search_provider.dart';
import '../../../../domain/models/provider_result.dart';
import '../../../../domain/models/provider_status.dart';
import '../../../../domain/models/search_modality.dart';
import '../../../../domain/models/search_request.dart';

class CrossrefProvider implements SearchProvider {
  final DioClient _client;

  CrossrefProvider(this._client);

  @override
  String get id => 'crossref';

  @override
  String get name => 'Crossref';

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
  double get trustWeight => 1.2;

  @override
  bool get supportsFastSweep => false;

  @override
  Future<List<ProviderResult>> search(
    SearchRequest request, {
    String? apiKey,
    CancelToken? cancelToken,
  }) async {
    final results = <ProviderResult>[];

    final dois = <String>{
      ...?request.artifact.documentMetadata?.dois,
      ...?request.artifact.textOsint?.dois,
    };

    for (final doi in dois.take(2)) {
      try {
        final resp = await _client.dio.get<dynamic>(
          'https://api.crossref.org/works/${Uri.encodeComponent(doi)}',
          cancelToken: cancelToken,
        );
        final map = resp.data is Map
            ? Map<String, dynamic>.from(resp.data as Map)
            : jsonDecode(resp.data.toString()) as Map<String, dynamic>;
        final msg = map['message'] as Map?;
        if (msg != null) {
          final hit = _parseItem(
            Map<String, dynamic>.from(msg),
            rank: results.length + 1,
            exactDoi: true,
          );
          if (hit != null) results.add(hit);
        }
      } catch (_) {}
    }

    final query = request.primaryQuery;
    if (query.isNotEmpty) {
      final resp = await _client.dio.get<dynamic>(
        'https://api.crossref.org/works',
        queryParameters: {
          'query.bibliographic': query,
          'rows': request.depth == SearchDepth.deepDive ? 10 : 6,
        },
        cancelToken: cancelToken,
      );
      final map = resp.data is Map
          ? Map<String, dynamic>.from(resp.data as Map)
          : jsonDecode(resp.data.toString()) as Map<String, dynamic>;
      final items = (map['message'] as Map?)?['items'] as List? ?? const [];
      for (final raw in items) {
        final hit = _parseItem(
          Map<String, dynamic>.from(raw as Map),
          rank: results.length + 1,
        );
        if (hit != null) results.add(hit);
      }
    }

    return results;
  }

  ProviderResult? _parseItem(
    Map<String, dynamic> item, {
    required int rank,
    bool exactDoi = false,
  }) {
    final titles = item['title'] as List?;
    final title =
        (titles != null && titles.isNotEmpty) ? titles.first.toString().trim() : '';
    if (title.isEmpty) return null;

    final doi = item['DOI'] as String?;
    final url = (item['URL'] as String?) ??
        (doi != null ? 'https://doi.org/$doi' : '');
    if (url.isEmpty) return null;

    final authorsRaw = item['author'] as List? ?? const [];
    final authors = authorsRaw
        .take(3)
        .map((a) {
          final m = a as Map;
          return '${m['given'] ?? ''} ${m['family'] ?? ''}'.trim();
        })
        .where((s) => s.isNotEmpty)
        .toList();

    final container = item['container-title'] as List?;
    final journal =
        (container != null && container.isNotEmpty) ? container.first.toString() : null;
    final refCount = (item['is-referenced-by-count'] as int?) ?? 0;

    String? pubYear;
    final pubParts =
        ((item['published'] ?? item['issued']) as Map?)?['date-parts'] as List?;
    if (pubParts != null &&
        pubParts.isNotEmpty &&
        pubParts.first is List &&
        (pubParts.first as List).isNotEmpty) {
      pubYear = (pubParts.first as List).first.toString();
    }

    return ProviderResult(
      providerId: id,
      providerName: name,
      title: title,
      url: url,
      snippet: [
        if (authors.isNotEmpty) authors.join(', '),
        if (journal != null && journal.isNotEmpty) journal,
        ?pubYear,
        if (doi != null) 'DOI: $doi',
        'Citations: $refCount',
      ].join(' · '),
      category: ResultCategory.pdfPaper,
      rank: rank,
      providerConfidence: exactDoi ? 0.99 : null,
      doi: doi,
      authorOrCreator: authors.isEmpty ? null : authors.join(', '),
      publishedDate: pubYear,
    );
  }

  @override
  Future<ProviderPingResult> testConnection({String? apiKey}) async {
    final sw = Stopwatch()..start();
    try {
      await _client.dio.get<dynamic>(
        'https://api.crossref.org/works',
        queryParameters: {'rows': 1},
      );
      sw.stop();
      return ProviderPingResult(
        success: true,
        latencyMs: sw.elapsedMilliseconds,
        message: 'Crossref DOI Registry active (${sw.elapsedMilliseconds}ms)',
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
