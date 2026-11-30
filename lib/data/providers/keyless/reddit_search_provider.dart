import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../../core/network/dio_client.dart';
import '../../../../domain/interfaces/search_provider.dart';
import '../../../../domain/models/provider_result.dart';
import '../../../../domain/models/provider_status.dart';
import '../../../../domain/models/search_modality.dart';
import '../../../../domain/models/search_request.dart';

class RedditSearchProvider implements SearchProvider {
  final DioClient _client;

  RedditSearchProvider(this._client);

  @override
  String get id => 'reddit';

  @override
  String get name => 'Reddit Detective';

  @override
  bool get requiresApiKey => false;

  @override
  Set<SearchModality> get supportedModalities => const {
        SearchModality.description,
        SearchModality.image,
        SearchModality.video,
        SearchModality.audio,
        SearchModality.exactText,
      };

  @override
  double get trustWeight => 1.15;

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

    // 1. Targeted detective subreddits for Describe-to-Find & Audio clues
    final subs = request.artifact.searchPlan?.targetSubreddits ??
        (request.modality == SearchModality.audio
            ? const ['NameThatSong', 'tipofmytongue']
            : const ['tipofmytongue', 'HelpMeFind', 'whatisthisthing']);

    if (request.modality == SearchModality.description ||
        request.modality == SearchModality.audio) {
      try {
        final multiSub = subs.take(4).join('+');
        final subResp = await _client.dio.get<dynamic>(
          'https://www.reddit.com/r/$multiSub/search.json',
          queryParameters: {
            'q': query,
            'restrict_sr': '1',
            'sort': 'relevance',
            'limit': 6,
            'raw_json': '1',
          },
          cancelToken: cancelToken,
        );
        results.addAll(_parseListing(subResp.data, startRank: 1));
      } catch (_) {}
    }

    // 2. Site-wide Reddit search
    try {
      final allResp = await _client.dio.get<dynamic>(
        'https://www.reddit.com/search.json',
        queryParameters: {
          'q': query,
          'sort': 'relevance',
          'limit': request.depth == SearchDepth.deepDive ? 8 : 5,
          'raw_json': '1',
        },
        cancelToken: cancelToken,
      );
      results.addAll(
        _parseListing(allResp.data, startRank: results.length + 1),
      );
    } catch (_) {
      if (results.isEmpty) rethrow;
    }

    return results;
  }

  List<ProviderResult> _parseListing(
    dynamic rawData, {
    required int startRank,
  }) {
    final map = rawData is Map
        ? Map<String, dynamic>.from(rawData)
        : jsonDecode(rawData.toString()) as Map<String, dynamic>;
    final children = (map['data'] as Map?)?['children'] as List? ?? const [];
    final hits = <ProviderResult>[];

    for (final child in children) {
      final rawPost = (child as Map)['data'];
      final post = rawPost is Map
          ? Map<String, dynamic>.from(rawPost)
          : const <String, dynamic>{};
      final title = (post['title'] as String? ?? '').trim();
      final permalink = (post['permalink'] as String? ?? '').trim();
      if (title.isEmpty || permalink.isEmpty) continue;

      final sub = post['subreddit_name_prefixed'] as String? ?? 'r/reddit';
      final flair = (post['link_flair_text'] as String? ?? '').trim();
      final selftext = (post['selftext'] as String? ?? '')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      final score = post['score'] ?? 0;
      final numComments = post['num_comments'] ?? 0;
      final thumb = post['thumbnail'] as String?;
      final validThumb =
          (thumb != null && thumb.startsWith('http')) ? thumb : null;
      final isSolved = flair.toLowerCase().contains('solved');

      hits.add(
        ProviderResult(
          providerId: id,
          providerName: name,
          title: '[$sub${flair.isNotEmpty ? ' · $flair' : ''}] $title',
          url: 'https://www.reddit.com$permalink',
          thumbnailUrl: validThumb,
          snippet: [
            '$score upvotes · $numComments comments',
            if (selftext.isNotEmpty)
              selftext.length > 200
                  ? '${selftext.substring(0, 200)}…'
                  : selftext,
          ].join(' — '),
          category: ResultCategory.discussion,
          rank: startRank + hits.length,
          providerConfidence: isSolved ? 0.88 : null,
          authorOrCreator: post['author'] != null ? 'u/${post['author']}' : null,
        ),
      );
    }

    return hits;
  }

  @override
  Future<ProviderPingResult> testConnection({String? apiKey}) async {
    final sw = Stopwatch()..start();
    try {
      await _client.dio.get<dynamic>(
        'https://www.reddit.com/r/tipofmytongue/search.json',
        queryParameters: {'q': 'movie', 'restrict_sr': '1', 'limit': 1},
      );
      sw.stop();
      return ProviderPingResult(
        success: true,
        latencyMs: sw.elapsedMilliseconds,
        message: 'Reddit JSON API active (${sw.elapsedMilliseconds}ms)',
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
