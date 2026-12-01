import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../../core/network/dio_client.dart';
import '../../../../domain/interfaces/search_provider.dart';
import '../../../../domain/models/provider_result.dart';
import '../../../../domain/models/provider_status.dart';
import '../../../../domain/models/search_modality.dart';
import '../../../../domain/models/search_request.dart';

class OpenLibraryProvider implements SearchProvider {
  final DioClient _client;

  OpenLibraryProvider(this._client);

  @override
  String get id => 'open_library';

  @override
  String get name => 'Open Library';

  @override
  bool get requiresApiKey => false;

  @override
  Set<SearchModality> get supportedModalities => const {
        SearchModality.description,
        SearchModality.pdf,
        SearchModality.document,
        SearchModality.exactText,
      };

  @override
  double get trustWeight => 1.05;

  @override
  bool get supportsFastSweep => false;

  @override
  Future<List<ProviderResult>> search(
    SearchRequest request, {
    String? apiKey,
    CancelToken? cancelToken,
  }) async {
    final isbns = <String>{
      ...?request.artifact.documentMetadata?.isbns,
      ...?request.artifact.textOsint?.isbns,
    };

    final query = isbns.isNotEmpty
        ? 'isbn:${isbns.first}'
        : (request.candidateQueries.isNotEmpty
            ? request.candidateQueries.first
            : request.primaryQuery);
    if (query.isEmpty || query.startsWith('http')) return const [];

    final resp = await _client.dio.get<dynamic>(
      'https://openlibrary.org/search.json',
      queryParameters: {
        'q': query,
        'limit': 8,
      },
      cancelToken: cancelToken,
    );

    final map = resp.data is Map
        ? Map<String, dynamic>.from(resp.data as Map)
        : jsonDecode(resp.data.toString()) as Map<String, dynamic>;
    final docs = map['docs'] as List? ?? const [];
    final results = <ProviderResult>[];

    for (int i = 0; i < docs.length; i++) {
      final doc = Map<String, dynamic>.from(docs[i] as Map);
      final title = (doc['title'] as String? ?? '').trim();
      final key = (doc['key'] as String? ?? '').trim();
      if (title.isEmpty || key.isEmpty) continue;

      final authors = (doc['author_name'] as List? ?? const [])
          .take(3)
          .map((e) => e.toString())
          .toList();
      final year = doc['first_publish_year']?.toString();
      final coverId = doc['cover_i'];
      final firstSentenceRaw = doc['first_sentence'];
      final firstSentence = firstSentenceRaw is List && firstSentenceRaw.isNotEmpty
          ? firstSentenceRaw.first.toString()
          : (firstSentenceRaw is String ? firstSentenceRaw : '');

      results.add(
        ProviderResult(
          providerId: id,
          providerName: name,
          title: title,
          url: 'https://openlibrary.org$key',
          thumbnailUrl: coverId != null
              ? 'https://covers.openlibrary.org/b/id/$coverId-M.jpg'
              : null,
          snippet: [
            if (authors.isNotEmpty) 'By ${authors.join(', ')}',
            if (year != null) 'First published $year',
            if (firstSentence.isNotEmpty) '"$firstSentence"',
          ].join(' · '),
          category: ResultCategory.book,
          rank: i + 1,
          providerConfidence: isbns.isNotEmpty ? 0.98 : null,
          authorOrCreator: authors.isEmpty ? null : authors.join(', '),
          publishedDate: year,
        ),
      );
    }

    return results;
  }

  @override
  Future<ProviderPingResult> testConnection({String? apiKey}) async {
    final sw = Stopwatch()..start();
    try {
      await _client.dio.get<dynamic>(
        'https://openlibrary.org/search.json',
        queryParameters: {'q': 'dune', 'limit': 1},
      );
      sw.stop();
      return ProviderPingResult(
        success: true,
        latencyMs: sw.elapsedMilliseconds,
        message: 'Open Library active (${sw.elapsedMilliseconds}ms)',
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
