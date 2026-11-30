import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../core/network/dio_client.dart';
import '../../../domain/interfaces/search_provider.dart';
import '../../../domain/models/extracted_artifact.dart';
import '../../../domain/models/provider_result.dart';
import '../../../domain/models/provider_status.dart';
import '../../../domain/models/search_modality.dart';
import '../../../domain/models/search_request.dart';

/// Google AI Studio (Gemini Free Tier) adapter for Describe-to-Find structured
/// query planning and clue reasoning.
class GeminiPlannerProvider implements SearchProvider {
  final DioClient _client;

  GeminiPlannerProvider(this._client);

  @override
  String get id => 'gemini_planner';

  @override
  String get name => 'Google Gemini AI Studio';

  @override
  bool get requiresApiKey => true;

  @override
  Set<SearchModality> get supportedModalities => const {
        SearchModality.description,
      };

  @override
  double get trustWeight => 1.15;

  @override
  bool get supportsFastSweep => false;

  static const String _endpoint =
      'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent';

  /// Deconstructs a vague human memory/description into structured search angles.
  Future<DescriptionSearchPlan?> generateSearchPlan(
    String description, {
    required String apiKey,
    CancelToken? cancelToken,
  }) async {
    final cleanKey = apiKey.trim();
    if (cleanKey.isEmpty || description.trim().isEmpty) return null;

    final systemPrompt = '''
You are an expert multimodal reverse-search query detective.
Given a user's vague description from memory, output ONLY valid JSON with these exact keys:
{
  "detected_intent": "movie_tv" | "music_audio" | "paper_pdf" | "visual_meme" | "anime_art" | "code_repo" | "product" | "general_memory",
  "exact_dork_queries": ["3 to 5 precision search queries including filetype:pdf, site:reddit.com/r/tipofmytongue, exact entities, or plot keywords"],
  "semantic_query": "concise natural-language semantic search query",
  "clue_tokens": ["6 to 12 weighted keywords, years, colors, creators, distinctive nouns"],
  "target_subreddits": ["tipofmytongue", "HelpMeFind", "whatisthisthing", "NameThatSong"],
  "extracted_years": ["any 4-digit years inferred"]
}
''';

    final payload = {
      'contents': [
        {
          'role': 'user',
          'parts': [
            {
              'text': '$systemPrompt\n\nUser description:\n${description.trim()}',
            },
          ],
        },
      ],
      'generationConfig': {
        'temperature': 0.2,
        'maxOutputTokens': 600,
        'responseMimeType': 'application/json',
      },
    };

    try {
      final resp = await _client.dio.post<dynamic>(
        '$_endpoint?key=$cleanKey',
        data: payload,
        cancelToken: cancelToken,
      );
      final map = resp.data is Map
          ? Map<String, dynamic>.from(resp.data as Map)
          : jsonDecode(resp.data.toString()) as Map<String, dynamic>;

      final candidates = map['candidates'] as List?;
      if (candidates == null || candidates.isEmpty) return null;
      final content = (candidates.first as Map)['content'] as Map?;
      final parts = content?['parts'] as List?;
      if (parts == null || parts.isEmpty) return null;

      var rawText = ((parts.first as Map)['text'] as String? ?? '').trim();
      if (rawText.startsWith('```')) {
        rawText = rawText
            .replaceAll(RegExp(r'^```(?:json)?\s*'), '')
            .replaceAll(RegExp(r'\s*```$'), '');
      }

      final parsed = jsonDecode(rawText) as Map<String, dynamic>;
      final dorks =
          List<String>.from(parsed['exact_dork_queries'] as List? ?? const [])
              .where((q) => q.trim().isNotEmpty)
              .toList();
      final clues =
          List<String>.from(parsed['clue_tokens'] as List? ?? const [])
              .where((c) => c.trim().isNotEmpty)
              .toList();
      final subs =
          List<String>.from(parsed['target_subreddits'] as List? ?? const []);
      final years =
          List<String>.from(parsed['extracted_years'] as List? ?? const []);

      return DescriptionSearchPlan(
        detectedIntent:
            (parsed['detected_intent'] as String?) ?? 'general_memory',
        usedAiPlanner: true,
        plannerEngine: 'Gemini 2.5 Flash (AI Studio)',
        exactDorkQueries: dorks,
        semanticQuery:
            (parsed['semantic_query'] as String?) ?? description.trim(),
        clueTokens: clues,
        targetSubreddits: subs,
        extractedYears: years,
      );
    } catch (_) {
      return null;
    }
  }

  /// Note: Gemini acts primarily as the Describe-to-Find planner; during direct
  /// search fan-out it returns empty hits so it never fabricates hallucinated URLs.
  @override
  Future<List<ProviderResult>> search(
    SearchRequest request, {
    String? apiKey,
    CancelToken? cancelToken,
  }) async {
    return const [];
  }

  @override
  Future<ProviderPingResult> testConnection({String? apiKey}) async {
    final cleanKey = apiKey?.trim() ?? '';
    if (cleanKey.isEmpty) {
      return const ProviderPingResult(
        success: false,
        latencyMs: 0,
        message: 'Paste a free Google AI Studio API key first.',
      );
    }
    final sw = Stopwatch()..start();
    try {
      final resp = await _client.dio.post<dynamic>(
        '$_endpoint?key=$cleanKey',
        data: {
          'contents': [
            {
              'parts': [
                {'text': 'Reply with OK'}
              ]
            }
          ],
          'generationConfig': {'maxOutputTokens': 8},
        },
      );
      sw.stop();
      if (resp.statusCode == 200) {
        return ProviderPingResult(
          success: true,
          latencyMs: sw.elapsedMilliseconds,
          message: 'Gemini AI Studio verified (${sw.elapsedMilliseconds}ms)',
        );
      }
      return ProviderPingResult(
        success: false,
        latencyMs: sw.elapsedMilliseconds,
        message: 'Unexpected HTTP ${resp.statusCode}',
      );
    } catch (e) {
      sw.stop();
      final mapped = DioClient.mapError(e);
      return ProviderPingResult(
        success: false,
        latencyMs: sw.elapsedMilliseconds,
        message: mapped.message,
      );
    }
  }
}
