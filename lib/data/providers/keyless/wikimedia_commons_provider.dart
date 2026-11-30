import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../../core/network/dio_client.dart';
import '../../../../domain/interfaces/search_provider.dart';
import '../../../../domain/models/provider_result.dart';
import '../../../../domain/models/provider_status.dart';
import '../../../../domain/models/search_modality.dart';
import '../../../../domain/models/search_request.dart';

class WikimediaCommonsProvider implements SearchProvider {
  final DioClient _client;

  WikimediaCommonsProvider(this._client);

  @override
  String get id => 'wikimedia_commons';

  @override
  String get name => 'Wikimedia Commons';

  @override
  bool get requiresApiKey => false;

  @override
  Set<SearchModality> get supportedModalities => const {
        SearchModality.image,
        SearchModality.video,
        SearchModality.description,
      };

  @override
  double get trustWeight => 1.2;

  @override
  bool get supportsFastSweep => true;

  @override
  Future<List<ProviderResult>> search(
    SearchRequest request, {
    String? apiKey,
    CancelToken? cancelToken,
  }) async {
    final results = <ProviderResult>[];

    // 1. Exact SHA-1 cryptographic file lookup when local media bytes exist
    final sha1Hex = request.artifact.sha1Hex;
    if (sha1Hex != null && sha1Hex.isNotEmpty) {
      try {
        final shaResp = await _client.dio.get<dynamic>(
          'https://commons.wikimedia.org/w/api.php',
          queryParameters: {
            'action': 'query',
            'list': 'allimages',
            'aisha1': sha1Hex,
            'aiprop': 'url|mime|timestamp|user',
            'format': 'json',
            'origin': '*',
          },
          cancelToken: cancelToken,
        );
        final map = shaResp.data is Map
            ? Map<String, dynamic>.from(shaResp.data as Map)
            : jsonDecode(shaResp.data.toString()) as Map<String, dynamic>;
        final images =
            (map['query'] as Map?)?['allimages'] as List? ?? const [];
        for (int i = 0; i < images.length; i++) {
          final img = Map<String, dynamic>.from(images[i] as Map);
          final descUrl = (img['descriptionurl'] as String?) ?? '';
          final directUrl = (img['url'] as String?) ?? '';
          if (descUrl.isEmpty) continue;
          results.add(
            ProviderResult(
              providerId: id,
              providerName: name,
              title: 'Exact SHA-1 Match: ${img['name'] ?? 'Wikimedia File'}',
              url: descUrl,
              snippet:
                  'Cryptographic SHA-1 exact file match on Wikimedia Commons ($sha1Hex). Uploaded by ${img['user'] ?? 'contributor'}.',
              thumbnailUrl: directUrl.isNotEmpty ? directUrl : null,
              mediaUrl: directUrl.isNotEmpty ? directUrl : null,
              category: ResultCategory.visualMedia,
              rank: results.length + 1,
              providerConfidence: 0.99,
              authorOrCreator: img['user'] as String?,
              publishedDate: img['timestamp'] as String?,
              extraMetadata: {'exactSha1': true},
            ),
          );
        }
      } catch (_) {}
    }

    // 2. Caption / OCR / Filename File-namespace search
    final query = request.primaryQuery;
    if (query.isNotEmpty && !query.startsWith('http')) {
      final searchResp = await _client.dio.get<dynamic>(
        'https://commons.wikimedia.org/w/api.php',
        queryParameters: {
          'action': 'query',
          'generator': 'search',
          'gsrsearch': query,
          'gsrnamespace': 6,
          'gsrlimit': 8,
          'prop': 'imageinfo',
          'iiprop': 'url|extmetadata|user|timestamp',
          'iiurlwidth': 420,
          'format': 'json',
          'origin': '*',
        },
        cancelToken: cancelToken,
      );

      final map = searchResp.data is Map
          ? Map<String, dynamic>.from(searchResp.data as Map)
          : jsonDecode(searchResp.data.toString()) as Map<String, dynamic>;
      final pages = (map['query'] as Map?)?['pages'] as Map?;
      if (pages != null) {
        for (final rawPage in pages.values) {
          final page = Map<String, dynamic>.from(rawPage as Map);
          final title = ((page['title'] as String?) ?? '')
              .replaceFirst(RegExp(r'^File:'), '');
          final infoList = page['imageinfo'] as List?;
          if (infoList == null || infoList.isEmpty) continue;
          final info = Map<String, dynamic>.from(infoList.first as Map);
          final descUrl = (info['descriptionurl'] as String?) ?? '';
          if (descUrl.isEmpty) continue;
          final thumbUrl =
              (info['thumburl'] ?? info['url']) as String?;
          final ext = info['extmetadata'] as Map?;
          final rawDesc =
              ((ext?['ImageDescription'] as Map?)?['value'] as String?) ?? '';
          final cleanDesc = rawDesc
              .replaceAll(RegExp(r'<[^>]*>'), '')
              .replaceAll(RegExp(r'\s+'), ' ')
              .trim();

          results.add(
            ProviderResult(
              providerId: id,
              providerName: name,
              title: title.isEmpty ? 'Wikimedia Commons Media' : title,
              url: descUrl,
              snippet: cleanDesc.isNotEmpty
                  ? cleanDesc
                  : 'Public media file hosted on Wikimedia Commons.',
              thumbnailUrl: thumbUrl,
              mediaUrl: info['url'] as String?,
              category: ResultCategory.visualMedia,
              rank: results.length + 1,
              authorOrCreator: info['user'] as String?,
              publishedDate: info['timestamp'] as String?,
            ),
          );
        }
      }
    }

    return results;
  }

  @override
  Future<ProviderPingResult> testConnection({String? apiKey}) async {
    final sw = Stopwatch()..start();
    try {
      await _client.dio.get<dynamic>(
        'https://commons.wikimedia.org/w/api.php',
        queryParameters: {
          'action': 'query',
          'meta': 'siteinfo',
          'format': 'json',
          'origin': '*',
        },
      );
      sw.stop();
      return ProviderPingResult(
        success: true,
        latencyMs: sw.elapsedMilliseconds,
        message: 'Wikimedia Commons active (${sw.elapsedMilliseconds}ms)',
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
