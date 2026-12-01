import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../core/network/dio_client.dart';
import '../../../domain/interfaces/search_provider.dart';
import '../../../domain/models/agent_report.dart';
import '../../../domain/models/extracted_artifact.dart';
import '../../../domain/models/fused_result.dart';
import '../../../domain/models/provider_result.dart';
import '../../../domain/models/provider_status.dart';
import '../../../domain/models/search_modality.dart';
import '../../../domain/models/search_request.dart';

/// Refinement decision returned by Gemini after inspecting Round 1 results.
class AgentRefinementDecision {
  final bool needsRefinement;
  final String reason;
  final List<String> pivotedQueries;
  final List<AgentCandidateHypothesis> newCandidates;

  const AgentRefinementDecision({
    required this.needsRefinement,
    required this.reason,
    this.pivotedQueries = const [],
    this.newCandidates = const [],
  });
}

/// Final grounded synthesis & semantic verification produced by Gemini after
/// inspecting retrieved search results.
class AgentSynthesisResult {
  final String? directAnswer;
  final String? explanation;
  final double confidence;
  final String? primaryVerifiedUrl;
  final List<String> rankedMatchingUrls;
  final List<AgentCandidateHypothesis> verifiedCandidates;
  final List<String> followUpSuggestions;

  const AgentSynthesisResult({
    this.directAnswer,
    this.explanation,
    this.confidence = 0.0,
    this.primaryVerifiedUrl,
    this.rankedMatchingUrls = const [],
    this.verifiedCandidates = const [],
    this.followUpSuggestions = const [],
  });
}

/// Google AI Studio (Gemini Free Tier) adapter for Describe-to-Find Detective
/// Agent reasoning:
/// 1. Understands vague human descriptions & hypothesizes candidate matches
/// 2. Inspects Round 1 results and pivots queries if hits miss the target
/// 3. Verifies & synthesizes a grounded answer from real retrieved URLs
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

  /// Phase 1: Understands what the user is describing, infers candidate entities,
  /// and produces verification + multi-angle queries.
  Future<DescriptionSearchPlan?> generateSearchPlan(
    String description, {
    required String apiKey,
    String? extraContext,
    CancelToken? cancelToken,
  }) async {
    final cleanKey = apiKey.trim();
    if (cleanKey.isEmpty || description.trim().isEmpty) return null;

    final systemPrompt = '''
You are Idris, an expert reverse-search detective agent.
The user is describing something from memory or imperfectly — do NOT simply repeat their phrasing as keywords. Understand what they are actually trying to find, hypothesize the most likely specific titles/entities/concepts/works, and generate precision search queries to verify those hypotheses across encyclopedias, media databases, papers, repos, and detective forums.

Output ONLY valid JSON with these exact keys:
{
  "detected_intent": "movie_tv" | "music_audio" | "paper_pdf" | "visual_meme" | "anime_art" | "code_repo" | "product" | "game" | "book" | "general_memory",
  "interpreted_meaning": "1 concise sentence explaining what the user is actually trying to find",
  "candidates": [
    {
      "name": "Exact title, entity, song, paper topic, or concept name",
      "kind": "Film" | "TV Series" | "Song" | "Game" | "Book" | "Paper" | "Software" | "Object" | "Concept",
      "rationale": "Brief reason why this fits the description",
      "confidence": 0.0 to 1.0
    }
  ],
  "verification_queries": ["2 to 4 clean queries combining candidate names or canonical descriptors to verify against Wikipedia/TMDB/web"],
  "exact_dork_queries": ["3 to 5 precision queries (e.g., site:reddit.com/r/tipofmytongue ..., filetype:pdf ..., plot keywords)"],
  "semantic_query": "concise search query representing the core subject (NOT conversational filler)",
  "clue_tokens": ["6 to 12 distinctive nouns, names, years, colors, mechanics, or traits"],
  "target_subreddits": ["relevant subreddits like tipofmytongue, HelpMeFind, whatisthisthing, NameThatSong, tipofmyjoystick"],
  "extracted_years": ["any 4-digit years explicitly stated or strongly implied"]
}
''';

    final userBlock = StringBuffer()
      ..writeln('User description:')
      ..writeln(description.trim());
    if (extraContext != null && extraContext.trim().isNotEmpty) {
      userBlock
        ..writeln()
        ..writeln('Additional artifact context:')
        ..writeln(extraContext.trim());
    }

    final parsed = await _postJsonPrompt(
      apiKey: cleanKey,
      prompt: '$systemPrompt\n\n${userBlock.toString()}',
      maxOutputTokens: 900,
      temperature: 0.2,
      cancelToken: cancelToken,
    );
    if (parsed == null) return null;

    final rawCandidates = parsed['candidates'] as List? ?? const [];
    final candidates = <AgentCandidateHypothesis>[];
    for (final item in rawCandidates.take(5)) {
      if (item is Map) {
        final name = (item['name'] as String? ?? '').trim();
        if (name.isEmpty) continue;
        candidates.add(
          AgentCandidateHypothesis(
            name: name,
            kind: (item['kind'] as String? ?? 'Match').trim(),
            rationale: (item['rationale'] as String? ?? '').trim(),
            confidence:
                ((item['confidence'] as num?)?.toDouble() ?? 0.5).clamp(0.0, 1.0),
          ),
        );
      }
    }

    final candidateNames = candidates.map((c) => c.name).toList();
    final verificationQueries = List<String>.from(
      parsed['verification_queries'] as List? ?? const [],
    ).where((q) => q.trim().isNotEmpty).toList();
    final dorks =
        List<String>.from(parsed['exact_dork_queries'] as List? ?? const [])
            .where((q) => q.trim().isNotEmpty)
            .toList();
    final clues = List<String>.from(parsed['clue_tokens'] as List? ?? const [])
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
          (parsed['semantic_query'] as String?)?.trim().isNotEmpty == true
              ? (parsed['semantic_query'] as String).trim()
              : (candidateNames.isNotEmpty
                  ? candidateNames.first
                  : description.trim()),
      clueTokens: clues,
      targetSubreddits: subs,
      extractedYears: years,
      interpretedMeaning: (parsed['interpreted_meaning'] as String?)?.trim(),
      candidateNames: candidateNames,
      verificationQueries: verificationQueries,
      candidates: candidates,
    );
  }

  /// Phase 2: Inspects Round 1 results and decides whether a pivoted Round 2
  /// search is needed to verify or recover from off-target keyword hits.
  Future<AgentRefinementDecision?> planRefinementRound({
    required String description,
    required DescriptionSearchPlan initialPlan,
    required List<FusedResult> roundOneResults,
    required String apiKey,
    CancelToken? cancelToken,
  }) async {
    final cleanKey = apiKey.trim();
    if (cleanKey.isEmpty || description.trim().isEmpty) return null;

    final topSnippets = roundOneResults.take(8).toList().asMap().entries.map((e) {
      final r = e.value;
      return '${e.key + 1}. [${r.matchedByProviderNames.join(', ')}] ${r.title}\n'
          '   URL: ${r.canonicalUrl}\n'
          '   Snippet: ${r.snippet}';
    }).join('\n');

    final prompt = '''
You are Idris, a reverse-search detective agent evaluating Round 1 search results.
User description: "${description.trim()}"
Understood intent: "${initialPlan.interpretedMeaning ?? initialPlan.semanticQuery}"
Initial candidates: ${initialPlan.candidateNames.join(', ')}

Round 1 retrieved results:
${topSnippets.isEmpty ? '(No results returned in Round 1)' : topSnippets}

Decide if Round 1 already contains strong authoritative hits for what the user actually meant, OR if we should run a pivoted Round 2 search (e.g., testing another candidate, using synonyms, searching plot/lyrics/mechanics differently, or checking Wikipedia/Reddit).

Output ONLY valid JSON:
{
  "needs_refinement": true | false,
  "reason": "1 short sentence explaining why Round 2 is or isn't needed",
  "pivoted_queries": ["2 to 3 fresh targeted search queries if needs_refinement is true, else []"],
  "new_candidates": [
    {"name": "...", "kind": "...", "rationale": "...", "confidence": 0.0 to 1.0}
  ]
}
''';

    final parsed = await _postJsonPrompt(
      apiKey: cleanKey,
      prompt: prompt,
      maxOutputTokens: 550,
      temperature: 0.2,
      cancelToken: cancelToken,
    );
    if (parsed == null) return null;

    final newCandidates = <AgentCandidateHypothesis>[];
    for (final item in (parsed['new_candidates'] as List? ?? const []).take(4)) {
      if (item is Map) {
        final name = (item['name'] as String? ?? '').trim();
        if (name.isEmpty) continue;
        newCandidates.add(
          AgentCandidateHypothesis(
            name: name,
            kind: (item['kind'] as String? ?? 'Match').trim(),
            rationale: (item['rationale'] as String? ?? '').trim(),
            confidence:
                ((item['confidence'] as num?)?.toDouble() ?? 0.5).clamp(0.0, 1.0),
          ),
        );
      }
    }

    return AgentRefinementDecision(
      needsRefinement: (parsed['needs_refinement'] as bool?) ?? false,
      reason: (parsed['reason'] as String? ?? '').trim(),
      pivotedQueries:
          List<String>.from(parsed['pivoted_queries'] as List? ?? const [])
              .where((q) => q.trim().isNotEmpty)
              .take(3)
              .toList(),
      newCandidates: newCandidates,
    );
  }

  /// Phase 3: Evaluates all retrieved results against the user's real intent,
  /// ranks the truly matching URLs, and produces a grounded Detective Verdict.
  Future<AgentSynthesisResult?> synthesizeAndVerify({
    required String description,
    required DescriptionSearchPlan plan,
    required List<AgentCandidateHypothesis> candidates,
    required List<FusedResult> results,
    required String apiKey,
    CancelToken? cancelToken,
  }) async {
    final cleanKey = apiKey.trim();
    if (cleanKey.isEmpty || results.isEmpty) return null;

    final resultCatalog = results.take(14).toList().asMap().entries.map((e) {
      final r = e.value;
      return '[${e.key}] Title: ${r.title}\n'
          '    URL: ${r.canonicalUrl}\n'
          '    Engines: ${r.matchedByProviderNames.join(', ')}\n'
          '    Snippet: ${r.snippet}';
    }).join('\n');

    final candidateSummary = candidates
        .map((c) => '- ${c.name} (${c.kind}): ${c.rationale}')
        .join('\n');

    final prompt = '''
You are Idris, a reverse-search detective agent synthesizing the final verdict.
User description: "${description.trim()}"
Understood intent: "${plan.interpretedMeaning ?? plan.semanticQuery}"
Hypothesized candidates:
${candidateSummary.isEmpty ? '(none)' : candidateSummary}

Retrieved live search results (ONLY cite URLs from this exact list; NEVER invent a URL):
$resultCatalog

Identify which retrieved result(s) truly match what the user is describing (even if the title doesn't repeat the user's exact words).

Output ONLY valid JSON:
{
  "direct_answer": "Clear, concise identification of the most likely match (or best summary if uncertain)",
  "explanation": "2 sentences max explaining how the retrieved evidence matches the user's clues",
  "confidence": 0.0 to 1.0,
  "primary_verified_url": "exact URL from the retrieved list above, or null",
  "ranked_matching_urls": ["up to 6 exact URLs from the retrieved list ordered by true semantic relevance"],
  "verified_candidates": [
    {
      "name": "Candidate name",
      "kind": "Type",
      "rationale": "Evidence note",
      "confidence": 0.0 to 1.0,
      "verified_by_search": true | false,
      "verified_url": "exact URL from retrieved list or null"
    }
  ],
  "follow_up_suggestions": ["2 to 3 short alternative search descriptions the user can tap to narrow down or pivot"]
}
''';

    final parsed = await _postJsonPrompt(
      apiKey: cleanKey,
      prompt: prompt,
      maxOutputTokens: 900,
      temperature: 0.15,
      cancelToken: cancelToken,
    );
    if (parsed == null) return null;

    final allowedUrls = results.map((r) => r.canonicalUrl).toSet();
    String? sanitizeUrl(dynamic raw) {
      if (raw is! String) return null;
      final clean = raw.trim();
      return allowedUrls.contains(clean) ? clean : null;
    }

    final rankedUrls = (parsed['ranked_matching_urls'] as List? ?? const [])
        .map(sanitizeUrl)
        .whereType<String>()
        .toList();

    final verifiedCandidates = <AgentCandidateHypothesis>[];
    for (final item in (parsed['verified_candidates'] as List? ?? const []).take(6)) {
      if (item is Map) {
        final name = (item['name'] as String? ?? '').trim();
        if (name.isEmpty) continue;
        final vUrl = sanitizeUrl(item['verified_url']);
        verifiedCandidates.add(
          AgentCandidateHypothesis(
            name: name,
            kind: (item['kind'] as String? ?? 'Match').trim(),
            rationale: (item['rationale'] as String? ?? '').trim(),
            confidence:
                ((item['confidence'] as num?)?.toDouble() ?? 0.5).clamp(0.0, 1.0),
            verifiedBySearch:
                ((item['verified_by_search'] as bool?) ?? false) && vUrl != null,
            verifiedUrl: vUrl,
          ),
        );
      }
    }

    return AgentSynthesisResult(
      directAnswer: (parsed['direct_answer'] as String?)?.trim(),
      explanation: (parsed['explanation'] as String?)?.trim(),
      confidence:
          ((parsed['confidence'] as num?)?.toDouble() ?? 0.6).clamp(0.0, 1.0),
      primaryVerifiedUrl: sanitizeUrl(parsed['primary_verified_url']) ??
          (rankedUrls.isNotEmpty ? rankedUrls.first : null),
      rankedMatchingUrls: rankedUrls,
      verifiedCandidates: verifiedCandidates,
      followUpSuggestions:
          List<String>.from(parsed['follow_up_suggestions'] as List? ?? const [])
              .where((s) => s.trim().isNotEmpty)
              .take(3)
              .toList(),
    );
  }

  Future<Map<String, dynamic>?> _postJsonPrompt({
    required String apiKey,
    required String prompt,
    required int maxOutputTokens,
    required double temperature,
    CancelToken? cancelToken,
  }) async {
    final payload = {
      'contents': [
        {
          'role': 'user',
          'parts': [
            {'text': prompt},
          ],
        },
      ],
      'generationConfig': {
        'temperature': temperature,
        'maxOutputTokens': maxOutputTokens,
        'responseMimeType': 'application/json',
      },
    };

    try {
      final resp = await _client.dio.post<dynamic>(
        '$_endpoint?key=$apiKey',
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
      return jsonDecode(rawText) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  /// Note: Gemini acts as the Detective Agent reasoning engine; during direct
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
