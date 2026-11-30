import 'package:dio/dio.dart';
import 'package:xml/xml.dart';

import '../../../../core/network/dio_client.dart';
import '../../../../domain/interfaces/search_provider.dart';
import '../../../../domain/models/provider_result.dart';
import '../../../../domain/models/provider_status.dart';
import '../../../../domain/models/search_modality.dart';
import '../../../../domain/models/search_request.dart';

class ArxivProvider implements SearchProvider {
  final DioClient _client;

  ArxivProvider(this._client);

  @override
  String get id => 'arxiv';

  @override
  String get name => 'arXiv';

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
    final arxivIds = <String>{
      ...?request.artifact.documentMetadata?.arxivIds,
      ...?request.artifact.textOsint?.arxivIds,
    };

    final queryParams = <String, dynamic>{
      'start': 0,
      'max_results': request.depth == SearchDepth.deepDive ? 10 : 6,
    };

    if (arxivIds.isNotEmpty) {
      queryParams['id_list'] = arxivIds.take(4).join(',');
    } else {
      final q = request.primaryQuery
          .replaceAll(RegExp(r'[^\w\s\-]'), ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      if (q.isEmpty) return const [];
      queryParams['search_query'] = 'all:$q';
    }

    final resp = await _client.dio.get<String>(
      'https://export.arxiv.org/api/query',
      queryParameters: queryParams,
      options: Options(responseType: ResponseType.plain),
      cancelToken: cancelToken,
    );

    final xmlStr = resp.data ?? '';
    if (xmlStr.isEmpty) return const [];

    final doc = XmlDocument.parse(xmlStr);
    final entries = doc.findAllElements('entry').toList();
    final results = <ProviderResult>[];

    for (int i = 0; i < entries.length; i++) {
      final entry = entries[i];
      final title = _textOf(entry, 'title').replaceAll(RegExp(r'\s+'), ' ').trim();
      final idUrl = _textOf(entry, 'id').trim();
      if (title.isEmpty || idUrl.isEmpty) continue;

      final summary =
          _textOf(entry, 'summary').replaceAll(RegExp(r'\s+'), ' ').trim();
      final published = _textOf(entry, 'published').split('T').first;
      final authors = entry
          .findElements('author')
          .map((a) => _textOf(a, 'name'))
          .where((n) => n.isNotEmpty)
          .take(3)
          .toList();

      String pdfUrl = idUrl;
      for (final link in entry.findElements('link')) {
        if (link.getAttribute('title') == 'pdf') {
          pdfUrl = link.getAttribute('href') ?? idUrl;
          break;
        }
      }

      results.add(
        ProviderResult(
          providerId: id,
          providerName: name,
          title: title,
          url: idUrl.replaceFirst('http://', 'https://'),
          mediaUrl: pdfUrl.replaceFirst('http://', 'https://'),
          snippet: summary.length > 260
              ? '${summary.substring(0, 260)}…'
              : summary,
          category: ResultCategory.pdfPaper,
          rank: i + 1,
          providerConfidence: arxivIds.isNotEmpty ? 0.98 : null,
          authorOrCreator: authors.isEmpty ? null : authors.join(', '),
          publishedDate: published.isEmpty ? null : published,
        ),
      );
    }

    return results;
  }

  String _textOf(XmlElement parent, String name) {
    final els = parent.findElements(name);
    return els.isEmpty ? '' : els.first.innerText;
  }

  @override
  Future<ProviderPingResult> testConnection({String? apiKey}) async {
    final sw = Stopwatch()..start();
    try {
      await _client.dio.get<String>(
        'https://export.arxiv.org/api/query',
        queryParameters: {'search_query': 'all:transformer', 'max_results': 1},
        options: Options(responseType: ResponseType.plain),
      );
      sw.stop();
      return ProviderPingResult(
        success: true,
        latencyMs: sw.elapsedMilliseconds,
        message: 'arXiv Atom API active (${sw.elapsedMilliseconds}ms)',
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
