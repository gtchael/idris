import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../../core/network/dio_client.dart';
import '../../../../domain/interfaces/search_provider.dart';
import '../../../../domain/models/provider_result.dart';
import '../../../../domain/models/provider_status.dart';
import '../../../../domain/models/search_modality.dart';
import '../../../../domain/models/search_request.dart';

class CoreAcProvider implements SearchProvider {
  final DioClient _client;

  CoreAcProvider(this._client);

  @override
  String get id => 'core_ac';

  @override
  String get name => 'CORE PDFs';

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
  double get trustWeight => 1.2;

  @override
  bool get supportsFastSweep => false;

  @override
  Future<List<ProviderResult>> search(
    SearchRequest request, {
    String? apiKey,
    CancelToken? cancelToken,
  }) async {
    final key = apiKey?.trim() ?? '';
    final query = request.primaryQuery;
    if (key.isEmpty || query.isEmpty) return const [];

    final resp = await _client.dio.get<dynamic>(
      'https://api.core.ac.uk/v3/search/works',
      queryParameters: {'q': query, 'limit': 8},
      options: Options(headers: {'Authorization': 'Bearer $key'}),
      cancelToken: cancelToken,
    );

    final map = resp.data is Map
        ? Map<String, dynamic>.from(resp.data as Map)
        : jsonDecode(resp.data.toString()) as Map<String, dynamic>;
    final items = map['results'] as List? ?? const [];
    final results = <ProviderResult>[];

    for (int i = 0; i < items.length; i++) {
      final work = Map<String, dynamic>.from(items[i] as Map);
      final title = (work['title'] as String? ?? '').trim();
      if (title.isEmpty) continue;

      final fullTextUrls = (work['sourceFulltextUrls'] as List? ?? const [])
          .map((e) => e.toString())
          .where((u) => u.startsWith('http'))
          .toList();
      final downloadUrl = (work['downloadUrl'] as String?)?.trim();
      final doi = work['doi'] as String?;

      final url = (downloadUrl != null && downloadUrl.startsWith('http'))
          ? downloadUrl
          : (fullTextUrls.isNotEmpty
              ? fullTextUrls.first
              : (doi != null ? 'https://doi.org/$doi' : ''));
      if (url.isEmpty) continue;

      final abs = (work['abstract'] as String? ?? '').trim();
      final authors = (work['authors'] as List? ?? const [])
          .take(3)
          .map((a) => (a is Map ? a['name'] : a)?.toString() ?? '')
          .where((s) => s.isNotEmpty)
          .toList();

      results.add(
        ProviderResult(
          providerId: id,
          providerName: name,
          title: title,
          url: url,
          snippet: abs.length > 240 ? '${abs.substring(0, 240)}…' : abs,
          category: ResultCategory.pdfPaper,
          rank: i + 1,
          doi: doi,
          authorOrCreator: authors.isEmpty ? null : authors.join(', '),
          publishedDate: work['yearPublished']?.toString(),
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
        message: 'Paste your free CORE v3 API key first.',
      );
    }
    final sw = Stopwatch()..start();
    try {
      await _client.dio.get<dynamic>(
        'https://api.core.ac.uk/v3/search/works',
        queryParameters: {'q': 'photovoltaics', 'limit': 1},
        options: Options(headers: {'Authorization': 'Bearer $key'}),
      );
      sw.stop();
      return ProviderPingResult(
        success: true,
        latencyMs: sw.elapsedMilliseconds,
        message: 'CORE v3 Open-Access API verified (${sw.elapsedMilliseconds}ms)',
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
