import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../../../core/network/dio_client.dart';
import '../../../../domain/interfaces/search_provider.dart';
import '../../../../domain/models/provider_result.dart';
import '../../../../domain/models/provider_status.dart';
import '../../../../domain/models/search_modality.dart';
import '../../../../domain/models/search_request.dart';

class TraceMoeProvider implements SearchProvider {
  final DioClient _client;

  TraceMoeProvider(this._client);

  @override
  String get id => 'trace_moe';

  @override
  String get name => 'trace.moe';

  @override
  bool get requiresApiKey => false;

  @override
  Set<SearchModality> get supportedModalities => const {
        SearchModality.image,
        SearchModality.video,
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
    final headers = <String, dynamic>{};
    if (apiKey != null && apiKey.trim().isNotEmpty) {
      headers['x-trace-secret'] = apiKey.trim();
    }

    // Multi-keyframe batch reverse search for Video Deep Dive
    final framesToQuery = <Uint8List>[];
    if (request.modality == SearchModality.video &&
        request.artifact.keyframes.isNotEmpty) {
      final selected =
          request.artifact.keyframes.where((k) => k.selected).toList();
      final limit = request.depth == SearchDepth.deepDive ? 3 : 1;
      for (final f in selected.take(limit)) {
        framesToQuery.add(f.bytes);
      }
    } else if (request.effectiveImageBytes != null) {
      framesToQuery.add(request.effectiveImageBytes!);
    }

    final results = <ProviderResult>[];

    if (framesToQuery.isNotEmpty) {
      for (int fIdx = 0; fIdx < framesToQuery.length; fIdx++) {
        final frameBytes = framesToQuery[fIdx];
        final form = FormData.fromMap({
          'image': MultipartFile.fromBytes(
            frameBytes,
            filename: 'frame_$fIdx.jpg',
          ),
        });
        final resp = await _client.dio.post<dynamic>(
          'https://api.trace.moe/search?anilistInfo',
          data: form,
          options: headers.isEmpty ? null : Options(headers: headers),
          cancelToken: cancelToken,
        );
        results.addAll(_parseTraceMoeResponse(resp.data, startRank: results.length + 1));
      }
      return results;
    }

    final imageUrl = request.effectiveImageUrl;
    if (imageUrl != null && imageUrl.isNotEmpty) {
      final resp = await _client.dio.get<dynamic>(
        'https://api.trace.moe/search',
        queryParameters: {
          'anilistInfo': '',
          'url': imageUrl,
        },
        options: headers.isEmpty ? null : Options(headers: headers),
        cancelToken: cancelToken,
      );
      return _parseTraceMoeResponse(resp.data, startRank: 1);
    }

    return const [];
  }

  List<ProviderResult> _parseTraceMoeResponse(
    dynamic rawData, {
    required int startRank,
  }) {
    final map = rawData is Map
        ? Map<String, dynamic>.from(rawData)
        : jsonDecode(rawData.toString()) as Map<String, dynamic>;
    final list = map['result'] as List? ?? const [];
    final hits = <ProviderResult>[];

    for (int i = 0; i < list.length && i < 6; i++) {
      final item = Map<String, dynamic>.from(list[i] as Map);
      final similarity = (item['similarity'] as num?)?.toDouble() ?? 0.0;
      if (similarity < 0.75) continue; // Filter low-confidence visual noise

      final rawAnilist = item['anilist'];
      final anilist = rawAnilist is Map
          ? Map<String, dynamic>.from(rawAnilist)
          : const <String, dynamic>{};
      final rawTitle = anilist['title'];
      final titleMap = rawTitle is Map
          ? Map<String, dynamic>.from(rawTitle)
          : const <String, dynamic>{};
      final title = (titleMap['english'] as String?) ??
          (titleMap['romaji'] as String?) ??
          (titleMap['native'] as String?) ??
          (item['filename'] as String?) ??
          'Anime Scene Match';

      final anilistId = anilist['id'];
      final episode = item['episode']?.toString() ?? '?';
      final fromSec = ((item['from'] as num?)?.toDouble() ?? 0).round();
      final ts = _formatSeconds(fromSec);
      final pct = (similarity * 100).toStringAsFixed(1);

      final url = anilistId != null
          ? 'https://anilist.co/anime/$anilistId'
          : 'https://trace.moe/';

      hits.add(
        ProviderResult(
          providerId: id,
          providerName: name,
          title: '$title (Episode $episode @ $ts)',
          url: url,
          snippet:
              'Visual frame similarity: $pct% · Episode $episode at timestamp $ts.',
          thumbnailUrl: item['image'] as String?,
          mediaUrl: item['video'] as String?,
          category: ResultCategory.visualMedia,
          rank: startRank + hits.length,
          providerConfidence: similarity.clamp(0.0, 1.0),
          extraMetadata: {
            'episode': episode,
            'timestamp': ts,
            'similarity': similarity,
          },
        ),
      );
    }
    return hits;
  }

  String _formatSeconds(int sec) {
    final m = (sec ~/ 60).toString().padLeft(2, '0');
    final s = (sec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Future<ProviderPingResult> testConnection({String? apiKey}) async {
    final sw = Stopwatch()..start();
    try {
      final resp = await _client.dio.get<dynamic>('https://api.trace.moe/me');
      sw.stop();
      final map = resp.data is Map
          ? Map<String, dynamic>.from(resp.data as Map)
          : <String, dynamic>{};
      final quota = map['quota'] ?? 1000;
      final used = map['quotaUsed'] ?? 0;
      return ProviderPingResult(
        success: true,
        latencyMs: sw.elapsedMilliseconds,
        message: 'trace.moe ready · Quota $used/$quota (${sw.elapsedMilliseconds}ms)',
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
