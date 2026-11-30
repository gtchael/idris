import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../../core/network/dio_client.dart';
import '../../../../domain/interfaces/search_provider.dart';
import '../../../../domain/models/provider_result.dart';
import '../../../../domain/models/provider_status.dart';
import '../../../../domain/models/search_modality.dart';
import '../../../../domain/models/search_request.dart';

class SauceNaoProvider implements SearchProvider {
  final DioClient _client;

  SauceNaoProvider(this._client);

  @override
  String get id => 'saucenao';

  @override
  String get name => 'SauceNAO';

  @override
  bool get requiresApiKey => true;

  @override
  Set<SearchModality> get supportedModalities => const {
        SearchModality.image,
        SearchModality.video,
      };

  @override
  double get trustWeight => 1.3;

  @override
  bool get supportsFastSweep => false;

  @override
  Future<List<ProviderResult>> search(
    SearchRequest request, {
    String? apiKey,
    CancelToken? cancelToken,
  }) async {
    final key = apiKey?.trim() ?? '';
    if (key.isEmpty) return const [];

    final bytes = request.effectiveImageBytes;
    final imageUrl = request.effectiveImageUrl;
    if (bytes == null && (imageUrl == null || imageUrl.isEmpty)) {
      return const [];
    }

    Response<dynamic> resp;
    if (bytes != null) {
      final form = FormData.fromMap({
        'file': MultipartFile.fromBytes(bytes, filename: 'query.jpg'),
      });
      resp = await _client.dio.post<dynamic>(
        'https://saucenao.com/search.php',
        queryParameters: {
          'output_type': 2,
          'numres': 8,
          'api_key': key,
        },
        data: form,
        cancelToken: cancelToken,
      );
    } else {
      resp = await _client.dio.get<dynamic>(
        'https://saucenao.com/search.php',
        queryParameters: {
          'output_type': 2,
          'numres': 8,
          'api_key': key,
          'url': imageUrl,
        },
        cancelToken: cancelToken,
      );
    }

    final map = resp.data is Map
        ? Map<String, dynamic>.from(resp.data as Map)
        : jsonDecode(resp.data.toString()) as Map<String, dynamic>;
    final list = map['results'] as List? ?? const [];
    final results = <ProviderResult>[];

    for (int i = 0; i < list.length; i++) {
      final entry = Map<String, dynamic>.from(list[i] as Map);
      final header = Map<String, dynamic>.from(entry['header'] as Map? ?? const {});
      final data = Map<String, dynamic>.from(entry['data'] as Map? ?? const {});

      final simPct = double.tryParse(header['similarity']?.toString() ?? '') ?? 0.0;
      if (simPct < 55.0) continue;

      final extUrls = (data['ext_urls'] as List? ?? const [])
          .map((e) => e.toString())
          .where((u) => u.startsWith('http'))
          .toList();
      final sourceUrl = extUrls.isNotEmpty
          ? extUrls.first
          : ((data['source']?.toString().startsWith('http') ?? false)
              ? data['source'].toString()
              : '');
      if (sourceUrl.isEmpty) continue;

      final title = (data['title'] ??
              data['eng_name'] ??
              data['material'] ??
              data['source'] ??
              'Artwork Match')
          .toString()
          .trim();
      final creator =
          (data['member_name'] ?? data['creator'] ?? data['author_name'])
              ?.toString();

      results.add(
        ProviderResult(
          providerId: id,
          providerName: name,
          title: title,
          url: sourceUrl,
          snippet: [
            'Similarity: ${simPct.toStringAsFixed(1)}%',
            if (creator != null && creator.isNotEmpty) 'Artist: $creator',
          ].join(' · '),
          thumbnailUrl: header['thumbnail'] as String?,
          category: ResultCategory.visualMedia,
          rank: results.length + 1,
          providerConfidence: (simPct / 100.0).clamp(0.0, 1.0),
          authorOrCreator: creator,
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
        message: 'Paste your SauceNAO API key first.',
      );
    }
    final sw = Stopwatch()..start();
    try {
      final resp = await _client.dio.get<dynamic>(
        'https://saucenao.com/search.php',
        queryParameters: {
          'output_type': 2,
          'numres': 1,
          'api_key': key,
          'url': 'https://saucenao.com/images/static/banner.gif',
        },
      );
      sw.stop();
      final map = resp.data is Map
          ? Map<String, dynamic>.from(resp.data as Map)
          : <String, dynamic>{};
      final status = (map['header'] as Map?)?['status'] as int? ?? 0;
      if (status < 0) {
        return ProviderPingResult(
          success: false,
          latencyMs: sw.elapsedMilliseconds,
          message: (map['header'] as Map?)?['message']?.toString() ??
              'Invalid SauceNAO API key',
        );
      }
      final rem = (map['header'] as Map?)?['long_remaining'] ?? '?';
      return ProviderPingResult(
        success: true,
        latencyMs: sw.elapsedMilliseconds,
        message: 'SauceNAO verified · $rem daily searches left (${sw.elapsedMilliseconds}ms)',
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
