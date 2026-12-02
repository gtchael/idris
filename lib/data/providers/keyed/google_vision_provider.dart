import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../../core/network/dio_client.dart';
import '../../../../domain/interfaces/search_provider.dart';
import '../../../../domain/models/provider_result.dart';
import '../../../../domain/models/provider_status.dart';
import '../../../../domain/models/search_modality.dart';
import '../../../../domain/models/search_request.dart';

class GoogleVisionProvider implements SearchProvider {
  final DioClient _client;

  GoogleVisionProvider(this._client);

  @override
  String get id => 'google_vision';

  @override
  String get name => 'Cloud Vision Web';

  @override
  bool get requiresApiKey => true;

  @override
  Set<SearchModality> get supportedModalities => const {
        SearchModality.image,
        SearchModality.video,
      };

  @override
  double get trustWeight => 1.35;

  @override
  bool get supportsFastSweep => true;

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

    final imagePayload = bytes != null
        ? {'content': base64Encode(bytes)}
        : {
            'source': {'imageUri': imageUrl},
          };

    final resp = await _client.dio.post<dynamic>(
      'https://vision.googleapis.com/v1/images:annotate?key=$key',
      data: {
        'requests': [
          {
            'image': imagePayload,
            'features': [
              {'type': 'WEB_DETECTION', 'maxResults': 10},
            ],
          },
        ],
      },
      cancelToken: cancelToken,
    );

    final map = resp.data is Map
        ? Map<String, dynamic>.from(resp.data as Map)
        : jsonDecode(resp.data.toString()) as Map<String, dynamic>;
    final responses = map['responses'] as List? ?? const [];
    if (responses.isEmpty) return const [];

    final webDetection =
        (responses.first as Map)['webDetection'] as Map? ?? const {};
    final bestGuesses = (webDetection['bestGuessLabels'] as List? ?? const [])
        .map((e) => (e as Map)['label']?.toString() ?? '')
        .where((s) => s.isNotEmpty)
        .toList();
    final entities = (webDetection['webEntities'] as List? ?? const [])
        .map((e) => (e as Map)['description']?.toString() ?? '')
        .where((s) => s.isNotEmpty)
        .take(8)
        .toList();

    final combinedVisualEntities = <String>{
      ...bestGuesses,
      ...entities,
    }.toList();

    final pages = webDetection['pagesWithMatchingImages'] as List? ?? const [];
    final results = <ProviderResult>[];

    for (int i = 0; i < pages.length; i++) {
      final page = Map<String, dynamic>.from(pages[i] as Map);
      final url = (page['url'] as String? ?? '').trim();
      if (url.isEmpty) continue;
      final rawTitle = (page['pageTitle'] as String? ?? '')
          .replaceAll(RegExp(r'<[^>]*>'), '')
          .trim();

      final fullMatches = page['fullMatchingImages'] as List? ?? const [];
      final partialMatches = page['partialMatchingImages'] as List? ?? const [];
      final thumb = fullMatches.isNotEmpty
          ? (fullMatches.first as Map)['url'] as String?
          : (partialMatches.isNotEmpty
              ? (partialMatches.first as Map)['url'] as String?
              : null);

      results.add(
        ProviderResult(
          providerId: id,
          providerName: name,
          title: rawTitle.isNotEmpty ? rawTitle : url,
          url: url,
          snippet: [
            fullMatches.isNotEmpty
                ? 'Exact pixel web match'
                : 'Partial visual match',
            if (bestGuesses.isNotEmpty) 'Best guess: ${bestGuesses.join(', ')}',
            if (entities.isNotEmpty) 'Entities: ${entities.take(5).join(', ')}',
          ].join(' · '),
          thumbnailUrl: thumb,
          category: ResultCategory.visualMedia,
          rank: i + 1,
          providerConfidence: fullMatches.isNotEmpty ? 0.96 : 0.80,
          extraMetadata: {
            if (combinedVisualEntities.isNotEmpty)
              'visual_entities': combinedVisualEntities,
          },
        ),
      );
    }

    // Even when no exact web page matched (common for cropped/mid-scene frames),
    // preserve Cloud Vision's best-guess & web entities so Stage 2 can verify them.
    if (results.isEmpty && combinedVisualEntities.isNotEmpty) {
      final topEntity = combinedVisualEntities.first;
      results.add(
        ProviderResult(
          providerId: id,
          providerName: name,
          title: '$topEntity (Cloud Vision Entity)',
          url:
              'https://www.google.com/search?q=${Uri.encodeQueryComponent(topEntity)}',
          snippet: [
            if (bestGuesses.isNotEmpty) 'Best guess: ${bestGuesses.join(', ')}',
            if (entities.isNotEmpty) 'Entities: ${entities.take(6).join(', ')}',
          ].join(' · '),
          category: ResultCategory.visualMedia,
          rank: 1,
          providerConfidence: 0.72,
          extraMetadata: {
            'visual_entities': combinedVisualEntities,
          },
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
        message: 'Paste your Google Cloud Vision API key first.',
      );
    }
    // 1x1 white PNG base64 probe
    const tinyPng =
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+ip1sAAAAASUVORK5CYII=';
    final sw = Stopwatch()..start();
    try {
      await _client.dio.post<dynamic>(
        'https://vision.googleapis.com/v1/images:annotate?key=$key',
        data: {
          'requests': [
            {
              'image': {'content': tinyPng},
              'features': [
                {'type': 'WEB_DETECTION', 'maxResults': 1},
              ],
            },
          ],
        },
      );
      sw.stop();
      return ProviderPingResult(
        success: true,
        latencyMs: sw.elapsedMilliseconds,
        message: 'Cloud Vision Web Detection verified (${sw.elapsedMilliseconds}ms)',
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
