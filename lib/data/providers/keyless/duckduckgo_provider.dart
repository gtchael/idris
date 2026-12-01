import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:html/parser.dart' as html_parser;

import '../../../../core/network/dio_client.dart';
import '../../../../domain/interfaces/search_provider.dart';
import '../../../../domain/models/provider_result.dart';
import '../../../../domain/models/provider_status.dart';
import '../../../../domain/models/search_modality.dart';
import '../../../../domain/models/search_request.dart';

class DuckDuckGoProvider implements SearchProvider {
  final DioClient _client;

  DuckDuckGoProvider(this._client);

  @override
  String get id => 'duckduckgo';

  @override
  String get name => 'DuckDuckGo';

  @override
  bool get requiresApiKey => false;

  @override
  Set<SearchModality> get supportedModalities => const {
        SearchModality.description,
        SearchModality.image,
        SearchModality.video,
        SearchModality.pdf,
        SearchModality.document,
        SearchModality.audio,
        SearchModality.exactText,
      };

  @override
  double get trustWeight => 1.1;

  @override
  bool get supportsFastSweep => true;

  @override
  Future<List<ProviderResult>> search(
    SearchRequest request, {
    String? apiKey,
    CancelToken? cancelToken,
  }) async {
    final query = request.primaryQuery;
    if (query.isEmpty) return const [];

    final results = <ProviderResult>[];

    // 1. Instant Answer API (works everywhere including Web)
    try {
      final iaResp = await _client.dio.get<dynamic>(
        'https://api.duckduckgo.com/',
        queryParameters: {
          'q': query,
          'format': 'json',
          'no_html': '1',
          'skip_disambig': '1',
        },
        cancelToken: cancelToken,
      );
      final map = iaResp.data is Map
          ? Map<String, dynamic>.from(iaResp.data as Map)
          : jsonDecode(iaResp.data.toString()) as Map<String, dynamic>;

      final abstractUrl = (map['AbstractURL'] as String? ?? '').trim();
      final abstractText = (map['AbstractText'] as String? ?? '').trim();
      final heading = (map['Heading'] as String? ?? '').trim();
      final image = (map['Image'] as String? ?? '').trim();

      if (abstractUrl.isNotEmpty && abstractText.isNotEmpty) {
        results.add(
          ProviderResult(
            providerId: id,
            providerName: name,
            title: heading.isNotEmpty ? heading : abstractUrl,
            url: abstractUrl,
            snippet: abstractText,
            thumbnailUrl: image.isNotEmpty
                ? (image.startsWith('http')
                    ? image
                    : 'https://duckduckgo.com$image')
                : null,
            category: ResultCategory.web,
            rank: results.length + 1,
          ),
        );
      }

      final related = map['RelatedTopics'] as List? ?? const [];
      for (final topic in related.take(5)) {
        if (topic is Map) {
          final firstUrl = (topic['FirstURL'] as String? ?? '').trim();
          final text = (topic['Text'] as String? ?? '').trim();
          if (firstUrl.isNotEmpty && text.isNotEmpty) {
            results.add(
              ProviderResult(
                providerId: id,
                providerName: name,
                title: text.split(' - ').first,
                url: firstUrl,
                snippet: text,
                category: ResultCategory.web,
                rank: results.length + 1,
              ),
            );
          }
        }
      }
    } catch (_) {}

    // 2. Lightweight HTML SERP parser on native platforms
    if (!kIsWeb) {
      final queriesToRun = request.depth == SearchDepth.deepDive
          ? request.expandedQueries.take(3).toList()
          : request.expandedQueries.take(2).toList();

      for (final q in queriesToRun) {
        try {
          final htmlResp = await _client.dio.get<String>(
            'https://html.duckduckgo.com/html/',
            queryParameters: {'q': q},
            options: Options(
              responseType: ResponseType.plain,
              headers: const {
                'Accept': 'text/html,application/xhtml+xml',
                'User-Agent':
                    'Mozilla/5.0 (Linux; Android 15) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36',
              },
            ),
            cancelToken: cancelToken,
          );

          final doc = html_parser.parse(htmlResp.data ?? '');
          final nodes = doc.querySelectorAll('.result');
          for (final node in nodes.take(8)) {
            final anchor = node.querySelector('a.result__a');
            if (anchor == null) continue;
            final title = anchor.text.trim();
            final rawHref = anchor.attributes['href'] ?? '';
            final cleanUrl = _unwrapDdgRedirect(rawHref);
            if (title.isEmpty || cleanUrl.isEmpty) continue;

            final snippetNode = node.querySelector('.result__snippet');
            final snippet = snippetNode?.text.trim() ?? '';

            results.add(
              ProviderResult(
                providerId: id,
                providerName: name,
                title: title,
                url: cleanUrl,
                snippet: snippet,
                category: cleanUrl.toLowerCase().endsWith('.pdf')
                    ? ResultCategory.pdfPaper
                    : ResultCategory.web,
                rank: results.length + 1,
              ),
            );
          }
        } catch (_) {}
      }
    }

    return results;
  }

  String _unwrapDdgRedirect(String rawHref) {
    var href = rawHref.trim();
    if (href.startsWith('//')) {
      href = 'https:$href';
    }
    final uri = Uri.tryParse(href);
    if (uri != null) {
      final uddg = uri.queryParameters['uddg'];
      if (uddg != null && uddg.startsWith('http')) {
        return uddg;
      }
    }
    return href.startsWith('http') ? href : '';
  }

  @override
  Future<ProviderPingResult> testConnection({String? apiKey}) async {
    final sw = Stopwatch()..start();
    try {
      await _client.dio.get<dynamic>(
        'https://api.duckduckgo.com/',
        queryParameters: {'q': 'flutter', 'format': 'json'},
      );
      sw.stop();
      return ProviderPingResult(
        success: true,
        latencyMs: sw.elapsedMilliseconds,
        message: 'DuckDuckGo Instant + HTML active (${sw.elapsedMilliseconds}ms)',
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
