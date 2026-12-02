import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../../core/network/dio_client.dart';
import '../../../../domain/interfaces/search_provider.dart';
import '../../../../domain/models/provider_result.dart';
import '../../../../domain/models/provider_status.dart';
import '../../../../domain/models/search_modality.dart';
import '../../../../domain/models/search_request.dart';

class TmdbProvider implements SearchProvider {
  final DioClient _client;

  TmdbProvider(this._client);

  @override
  String get id => 'tmdb';

  @override
  String get name => 'TMDB Film/TV';

  @override
  bool get requiresApiKey => true;

  @override
  Set<SearchModality> get supportedModalities => const {
        SearchModality.description,
        SearchModality.image,
        SearchModality.video,
        SearchModality.exactText,
      };

  @override
  double get trustWeight => 1.3;

  @override
  bool get supportsFastSweep => false;

  static String _cleanTitleForTmdb(String raw) {
    return raw
        .replaceAll(RegExp(r'\s*\((?:19|20)\d{2}\)\s*'), ' ')
        .replaceAll(RegExp(r'\s*[·—-]\s*(?:Film|Movie|TV Series|TV Show|Anime).*$', caseSensitive: false), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  @override
  Future<List<ProviderResult>> search(
    SearchRequest request, {
    String? apiKey,
    CancelToken? cancelToken,
  }) async {
    final key = apiKey?.trim() ?? '';
    final rawCandidates = <String>[
      ...request.candidateQueries.take(3),
      if (request.candidateQueries.isEmpty &&
          request.modality != SearchModality.image &&
          request.modality != SearchModality.video)
        request.primaryQuery,
    ];
    final queries = rawCandidates
        .map(_cleanTitleForTmdb)
        .where((q) => q.length >= 2)
        .toSet()
        .toList();
    if (key.isEmpty || queries.isEmpty) return const [];

    final isBearer = key.length > 45;
    final results = <ProviderResult>[];
    final seenUrls = <String>{};

    for (final query in queries) {
      final resp = await _client.dio.get<dynamic>(
        'https://api.themoviedb.org/3/search/multi',
        queryParameters: {
          'query': query,
          'include_adult': 'false',
          if (!isBearer) 'api_key': key,
        },
        options: isBearer
            ? Options(headers: {'Authorization': 'Bearer $key'})
            : null,
        cancelToken: cancelToken,
      );

      final map = resp.data is Map
          ? Map<String, dynamic>.from(resp.data as Map)
          : jsonDecode(resp.data.toString()) as Map<String, dynamic>;
      final list = map['results'] as List? ?? const [];

      for (int i = 0; i < list.length && i < 6; i++) {
        final item = Map<String, dynamic>.from(list[i] as Map);
        final mediaType = item['media_type']?.toString() ?? 'movie';
        if (mediaType != 'movie' && mediaType != 'tv') continue;

        final itemId = item['id'];
        final title = ((item['title'] ?? item['name']) as String? ?? '').trim();
        if (itemId == null || title.isEmpty) continue;

        final url = 'https://www.themoviedb.org/$mediaType/$itemId';
        if (!seenUrls.add(url)) continue;

        final date =
            ((item['release_date'] ?? item['first_air_date']) as String? ?? '');
        final year = date.isNotEmpty ? date.split('-').first : null;
        final overview = (item['overview'] as String? ?? '').trim();
        final poster = item['poster_path'] as String?;
        final rating = (item['vote_average'] as num?)?.toStringAsFixed(1);

        results.add(
          ProviderResult(
            providerId: id,
            providerName: name,
            title: '$title${year != null ? ' ($year)' : ''} · ${mediaType.toUpperCase()}',
            url: url,
            thumbnailUrl:
                poster != null ? 'https://image.tmdb.org/t/p/w342$poster' : null,
            snippet: [
              if (rating != null && rating != '0.0') 'TMDB ★ $rating',
              if (overview.isNotEmpty) overview,
            ].join(' — '),
            category: ResultCategory.visualMedia,
            rank: results.length + 1,
            publishedDate: date.isEmpty ? null : date,
          ),
        );
      }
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
        message: 'Paste your free TMDB v3 Key or v4 Read Token first.',
      );
    }
    final isBearer = key.length > 45;
    final sw = Stopwatch()..start();
    try {
      await _client.dio.get<dynamic>(
        'https://api.themoviedb.org/3/configuration',
        queryParameters: {if (!isBearer) 'api_key': key},
        options: isBearer
            ? Options(headers: {'Authorization': 'Bearer $key'})
            : null,
      );
      sw.stop();
      return ProviderPingResult(
        success: true,
        latencyMs: sw.elapsedMilliseconds,
        message: 'TMDB API verified (${sw.elapsedMilliseconds}ms)',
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
