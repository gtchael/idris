import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../../core/network/dio_client.dart';
import '../../../../domain/interfaces/search_provider.dart';
import '../../../../domain/models/provider_result.dart';
import '../../../../domain/models/provider_status.dart';
import '../../../../domain/models/search_modality.dart';
import '../../../../domain/models/search_request.dart';

class InternetArchiveProvider implements SearchProvider {
  final DioClient _client;

  InternetArchiveProvider(this._client);

  @override
  String get id => 'internet_archive';

  @override
  String get name => 'Internet Archive';

  @override
  bool get requiresApiKey => false;

  @override
  Set<SearchModality> get supportedModalities => const {
        SearchModality.description,
        SearchModality.pdf,
        SearchModality.document,
        SearchModality.video,
        SearchModality.audio,
        SearchModality.exactText,
      };

  @override
  double get trustWeight => 1.1;

  @override
  bool get supportsFastSweep => false;

  @override
  Future<List<ProviderResult>> search(
    SearchRequest request, {
    String? apiKey,
    CancelToken? cancelToken,
  }) async {
    final results = <ProviderResult>[];

    // 1. Wayback Machine CDX URL History when URLs are detected in OSINT/query
    final detectedUrls = request.artifact.textOsint?.detectedUrls ?? const [];
    final rawTrimmed = request.rawQuery.trim();
    final targetUrl = detectedUrls.isNotEmpty
        ? detectedUrls.first
        : (rawTrimmed.startsWith('http') ? rawTrimmed : null);

    if (targetUrl != null) {
      try {
        final cdxResp = await _client.dio.get<dynamic>(
          'https://web.archive.org/cdx/search/cdx',
          queryParameters: {
            'url': targetUrl,
            'output': 'json',
            'limit': 6,
            'fl': 'timestamp,original,mimetype,statuscode',
            'filter': 'statuscode:200',
            'collapse': 'timestamp:6',
          },
          cancelToken: cancelToken,
        );
        final rows = cdxResp.data is List
            ? cdxResp.data as List
            : jsonDecode(cdxResp.data.toString()) as List;
        // Row 0 is header ["timestamp","original","mimetype","statuscode"]
        for (int i = 1; i < rows.length; i++) {
          final row = rows[i] as List;
          if (row.length < 2) continue;
          final ts = row[0].toString();
          final orig = row[1].toString();
          final year = ts.length >= 4 ? ts.substring(0, 4) : ts;
          final month = ts.length >= 6 ? ts.substring(4, 6) : '01';
          final day = ts.length >= 8 ? ts.substring(6, 8) : '01';

          results.add(
            ProviderResult(
              providerId: id,
              providerName: 'Wayback Machine',
              title: 'Archived Snapshot ($year-$month-$day) · $orig',
              url: 'https://web.archive.org/web/$ts/$orig',
              snippet:
                  'Historical Wayback Machine CDX snapshot captured on $year-$month-$day (${row.length > 2 ? row[2] : 'text/html'}).',
              category: ResultCategory.archive,
              rank: results.length + 1,
              publishedDate: '$year-$month-$day',
            ),
          );
        }
      } catch (_) {}
    }

    // 2. Internet Archive AdvancedSearch across texts, movies, audio, software
    final query = request.primaryQuery;
    if (query.isNotEmpty && !query.startsWith('http')) {
      String qExpr = query;
      if (request.modality == SearchModality.audio) {
        qExpr = '($query) AND mediatype:(audio OR etree)';
      } else if (request.modality == SearchModality.video) {
        qExpr = '($query) AND mediatype:(movies)';
      } else if (request.modality == SearchModality.pdf ||
          request.modality == SearchModality.document) {
        qExpr = '($query) AND mediatype:(texts)';
      }

      final resp = await _client.dio.get<dynamic>(
        'https://archive.org/advancedsearch.php',
        queryParameters: {
          'q': qExpr,
          'fl[]': [
            'identifier',
            'title',
            'description',
            'mediatype',
            'creator',
            'date',
          ],
          'rows': 8,
          'page': 1,
          'output': 'json',
        },
        cancelToken: cancelToken,
      );

      final map = resp.data is Map
          ? Map<String, dynamic>.from(resp.data as Map)
          : jsonDecode(resp.data.toString()) as Map<String, dynamic>;
      final docs = (map['response'] as Map?)?['docs'] as List? ?? const [];

      for (final raw in docs) {
        final doc = Map<String, dynamic>.from(raw as Map);
        final identifier = (doc['identifier'] as String? ?? '').trim();
        if (identifier.isEmpty) continue;
        final title = (doc['title']?.toString() ?? identifier).trim();
        final descRaw = doc['description']?.toString() ?? '';
        final cleanDesc = descRaw
            .replaceAll(RegExp(r'<[^>]*>'), '')
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();
        final mediaType = doc['mediatype']?.toString() ?? 'archive';

        results.add(
          ProviderResult(
            providerId: id,
            providerName: name,
            title: title,
            url: 'https://archive.org/details/$identifier',
            thumbnailUrl: 'https://archive.org/services/img/$identifier',
            snippet: cleanDesc.isNotEmpty
                ? (cleanDesc.length > 220
                    ? '${cleanDesc.substring(0, 220)}…'
                    : cleanDesc)
                : 'Internet Archive ($mediaType) item.',
            category: ResultCategory.archive,
            rank: results.length + 1,
            authorOrCreator: doc['creator']?.toString(),
            publishedDate: doc['date']?.toString(),
          ),
        );
      }
    }

    return results;
  }

  @override
  Future<ProviderPingResult> testConnection({String? apiKey}) async {
    final sw = Stopwatch()..start();
    try {
      await _client.dio.get<dynamic>(
        'https://archive.org/advancedsearch.php',
        queryParameters: {'q': 'apollo', 'rows': 1, 'output': 'json'},
      );
      sw.stop();
      return ProviderPingResult(
        success: true,
        latencyMs: sw.elapsedMilliseconds,
        message: 'Internet Archive & Wayback CDX active (${sw.elapsedMilliseconds}ms)',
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
