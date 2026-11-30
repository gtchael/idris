import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../../core/network/dio_client.dart';
import '../../../../domain/interfaces/search_provider.dart';
import '../../../../domain/models/provider_result.dart';
import '../../../../domain/models/provider_status.dart';
import '../../../../domain/models/search_modality.dart';
import '../../../../domain/models/search_request.dart';

/// Hybrid GitHub Search Provider:
/// - Works keyless out of the box for Repository search!
/// - Unlocks Code Search & 30 req/min rate limit when optional free GitHub PAT is pasted.
class GithubSearchProvider implements SearchProvider {
  final DioClient _client;

  GithubSearchProvider(this._client);

  @override
  String get id => 'github_search';

  @override
  String get name => 'GitHub';

  @override
  bool get requiresApiKey => false;

  @override
  Set<SearchModality> get supportedModalities => const {
        SearchModality.description,
        SearchModality.exactText,
        SearchModality.document,
        SearchModality.pdf,
      };

  @override
  double get trustWeight => 1.15;

  @override
  bool get supportsFastSweep => false;

  @override
  Future<List<ProviderResult>> search(
    SearchRequest request, {
    String? apiKey,
    CancelToken? cancelToken,
  }) async {
    final query = request.primaryQuery;
    if (query.isEmpty || query.startsWith('http')) return const [];

    // Skip GitHub on vague movie/song descriptions unless code/paper/exactText
    final intent = request.artifact.searchPlan?.detectedIntent;
    if (request.modality == SearchModality.description &&
        intent != null &&
        intent != 'code_repo' &&
        intent != 'paper_pdf' &&
        intent != 'general_memory') {
      return const [];
    }

    final pat = apiKey?.trim() ?? '';
    final headers = <String, dynamic>{
      'Accept': 'application/vnd.github+json',
      if (pat.isNotEmpty) 'Authorization': 'Bearer $pat',
    };

    final results = <ProviderResult>[];

    // 1. Exact Code Search when PAT is provided and input is code/exactText
    if (pat.isNotEmpty &&
        (request.artifact.textOsint?.isCodeSnippet == true ||
            request.modality == SearchModality.exactText)) {
      try {
        final codeResp = await _client.dio.get<dynamic>(
          'https://api.github.com/search/code',
          queryParameters: {'q': query, 'per_page': 5},
          options: Options(headers: headers),
          cancelToken: cancelToken,
        );
        final map = codeResp.data is Map
            ? Map<String, dynamic>.from(codeResp.data as Map)
            : jsonDecode(codeResp.data.toString()) as Map<String, dynamic>;
        final items = map['items'] as List? ?? const [];
        for (final raw in items) {
          final item = Map<String, dynamic>.from(raw as Map);
          final htmlUrl = (item['html_url'] as String? ?? '').trim();
          final path = (item['path'] as String? ?? '').trim();
          final repoName =
              ((item['repository'] as Map?)?['full_name'] as String? ?? '');
          if (htmlUrl.isEmpty) continue;
          results.add(
            ProviderResult(
              providerId: id,
              providerName: 'GitHub Code',
              title: '$repoName · $path',
              url: htmlUrl,
              snippet: 'Exact file match in repository $repoName ($path).',
              category: ResultCategory.codeRepo,
              rank: results.length + 1,
            ),
          );
        }
      } catch (_) {}
    }

    // 2. Repository Search (always works keyless!)
    final repoResp = await _client.dio.get<dynamic>(
      'https://api.github.com/search/repositories',
      queryParameters: {'q': query, 'per_page': 6},
      options: Options(headers: headers),
      cancelToken: cancelToken,
    );
    final map = repoResp.data is Map
        ? Map<String, dynamic>.from(repoResp.data as Map)
        : jsonDecode(repoResp.data.toString()) as Map<String, dynamic>;
    final items = map['items'] as List? ?? const [];

    for (final raw in items) {
      final repo = Map<String, dynamic>.from(raw as Map);
      final fullName = (repo['full_name'] as String? ?? '').trim();
      final htmlUrl = (repo['html_url'] as String? ?? '').trim();
      if (fullName.isEmpty || htmlUrl.isEmpty) continue;
      final desc = (repo['description'] as String? ?? '').trim();
      final stars = repo['stargazers_count'] ?? 0;
      final lang = repo['language'] as String?;

      results.add(
        ProviderResult(
          providerId: id,
          providerName: name,
          title: fullName,
          url: htmlUrl,
          thumbnailUrl: (repo['owner'] as Map?)?['avatar_url'] as String?,
          snippet: [
            '★ $stars',
            ?lang,
            if (desc.isNotEmpty) desc,
          ].join(' · '),
          category: ResultCategory.codeRepo,
          rank: results.length + 1,
          publishedDate: (repo['updated_at'] as String?)?.split('T').first,
        ),
      );
    }

    return results;
  }

  @override
  Future<ProviderPingResult> testConnection({String? apiKey}) async {
    final pat = apiKey?.trim() ?? '';
    final sw = Stopwatch()..start();
    try {
      final resp = await _client.dio.get<dynamic>(
        'https://api.github.com/rate_limit',
        options: Options(
          headers: {
            'Accept': 'application/vnd.github+json',
            if (pat.isNotEmpty) 'Authorization': 'Bearer $pat',
          },
        ),
      );
      sw.stop();
      final map = resp.data is Map
          ? Map<String, dynamic>.from(resp.data as Map)
          : <String, dynamic>{};
      final searchLimit =
          ((map['resources'] as Map?)?['search'] as Map?)?['remaining'] ?? '?';
      return ProviderPingResult(
        success: true,
        latencyMs: sw.elapsedMilliseconds,
        message:
            'GitHub ${pat.isEmpty ? 'Keyless' : 'PAT'} active · $searchLimit req/min left (${sw.elapsedMilliseconds}ms)',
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
