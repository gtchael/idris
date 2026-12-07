import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:image/image.dart' as img;

import '../../../core/network/dio_client.dart';
import '../../../domain/interfaces/search_provider.dart';
import '../../../domain/models/agent_report.dart';
import '../../../domain/models/extracted_artifact.dart';
import '../../../domain/models/fused_result.dart';
import '../../../domain/models/provider_result.dart';
import '../../../domain/models/provider_status.dart';
import '../../../domain/models/search_modality.dart';
import '../../../domain/models/search_request.dart';

/// Grounded visual identification returned by Gemini Vision after inspecting
/// both the image pixels and Stage 1 reverse-image search evidence.
class VisualIdentificationResult {
  final String detectedIntent;
  final String subjectSummary;
  final String directAnswer;
  final String explanation;
  final double confidence;
  final List<AgentCandidateHypothesis> candidates;
  final List<String> verificationQueries;
  final List<String> clueTokens;
  final List<String> followUpSuggestions;
  final bool hasInputConflict;
  final String? conflictSummary;
  final String? fileEntitySummary;
  final String? textQuerySummary;

  const VisualIdentificationResult({
    required this.detectedIntent,
    required this.subjectSummary,
    required this.directAnswer,
    required this.explanation,
    this.confidence = 0.7,
    this.candidates = const [],
    this.verificationQueries = const [],
    this.clueTokens = const [],
    this.followUpSuggestions = const [],
    this.hasInputConflict = false,
    this.conflictSummary,
    this.fileEntitySummary,
    this.textQuerySummary,
  });
}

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
        SearchModality.image,
        SearchModality.video,
      };

  @override
  double get trustWeight => 1.15;

  @override
  bool get supportsFastSweep => false;

  static const String _aiStudioBase =
      'https://generativelanguage.googleapis.com/v1beta/models';

  /// Active Gemini multimodal models tried in priority order so transient 503
  /// demand spikes or model deprecations fail over automatically.
  static const List<String> _modelFallbackChain = [
    'gemini-3.5-flash-lite',
    'gemini-3.1-flash-lite',
    'gemini-3.8-flash',
    'gemini-3.5-flash',
    'gemini-flash-latest',
  ];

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

  /// Multimodal Visual Detective: inspects the actual image bytes together with
  /// live Stage 1 reverse-image results, Cloud Vision web entities, and Yandex/Lens
  /// tags to accurately identify movies, TV shows, anime, games, people, products,
  /// landmarks, or anything else without hallucinating.
  Future<VisualIdentificationResult?> identifyVisualFromEvidence({
    Uint8List? imageBytes,
    required List<FusedResult> visualSearchResults,
    required List<String> visualEntitiesAndTags,
    required String apiKey,
    String? userPrompt,
    String? ocrText,
    CancelToken? cancelToken,
  }) async {
    final cleanKey = apiKey.trim();
    if (cleanKey.isEmpty) return null;
    if (imageBytes == null &&
        visualSearchResults.isEmpty &&
        visualEntitiesAndTags.isEmpty) {
      return null;
    }

    final evidenceHits = visualSearchResults.take(10).toList().asMap().entries.map((e) {
      final r = e.value;
      return '[${e.key + 1}] (${r.matchedByProviderNames.join(', ')}) ${r.title}\n'
          '    URL: ${r.canonicalUrl}\n'
          '    Snippet: ${r.snippet}';
    }).join('\n');

    final entitiesBlock = visualEntitiesAndTags.isNotEmpty
        ? visualEntitiesAndTags.take(18).join(', ')
        : '(none)';

    final prompt = '''
You are Idris, an expert forensic visual reverse-search detective.
Your job is to accurately identify WHAT this picture shows — especially movies, TV shows, anime, video games, actors/characters, artworks, products, landmarks, or memes.

CRITICAL ACCURACY RULES:
1. Examine the image carefully (actors' faces, costumes, lighting, cinematography, aspect ratio, subtitles, UI, logos, art style, objects, locations).
2. Cross-reference what you visually see with the live reverse-image search evidence below (Google Lens, Google Reverse Image, Yandex Visual, Cloud Vision Web Detection, trace.moe).
3. If the live reverse-image hits clearly confirm the exact movie/show/subject, strongly prefer the evidence-backed title.
4. If reverse-image hits are noisy or off-target (common for cropped/dark/mid-scene frames), rely on your direct visual recognition of the actors, scene, or object — but NEVER fabricate a random title if you are unsure; lower confidence and list the top plausible candidates.
5. For movies/TV shows/anime/games, put the CLEAN canonical title in "candidates[i].name" (e.g. "Interstellar", "Breaking Bad", "Spirited Away") WITHOUT "(2014)" or "— Film" so database lookups on TMDB and Wikipedia succeed cleanly.
6. CROSS-MODAL CONFLICT CHECK: If a "User note" is provided below, compare what the user typed against what is ACTUALLY shown in the picture/video frame:
   - If the user note is just a generic question/request (e.g. "what movie is this?", "find the source", "who is this?") OR accurately describes/relates to the picture, set "has_input_conflict": false.
   - If the user note asks about or describes a DIFFERENT subject/movie/song/topic than what is actually shown in the picture/video frame, set "has_input_conflict": true, clearly describe the mismatch in "conflict_summary", put what the picture actually shows in "file_entity_summary", and put what the text asked about in "text_query_summary". NEVER fabricate a fake hybrid combining two unrelated subjects — accurately identify the actual picture in "direct_answer" and "candidates".

${userPrompt != null && userPrompt.trim().isNotEmpty ? 'User note: "${userPrompt.trim()}"\n' : ''}${ocrText != null && ocrText.trim().isNotEmpty ? 'On-device OCR text lifted from image: "${ocrText.trim()}"\n' : ''}Detected reverse-image entities/tags/labels: $entitiesBlock

Live Stage 1 reverse-image hits:
${evidenceHits.isEmpty ? '(No direct web hits returned)' : evidenceHits}

Output ONLY valid JSON:
{
  "detected_intent": "movie_tv" | "anime_art" | "game" | "music_audio" | "product" | "visual_meme" | "book" | "general_memory",
  "subject_summary": "1 concise sentence describing what is in the picture",
  "direct_answer": "Exact identification (e.g. 'Interstellar (2014) · Film' or 'Breaking Bad · TV Series' or exact subject name)",
  "explanation": "1 to 2 sentences explaining the visual cues and/or reverse-image evidence that confirm this match",
  "confidence": 0.0 to 1.0,
  "has_input_conflict": true | false,
  "conflict_summary": "If has_input_conflict is true, 1 concise sentence explaining how the attached media differs from the typed text; otherwise empty string",
  "file_entity_summary": "Short label of what the attached image/video actually depicts",
  "text_query_summary": "Short label of what the user's typed note asked for (or empty string if none)",
  "candidates": [
    {
      "name": "Clean canonical title or entity name for TMDB/Wikipedia lookup",
      "kind": "Film" | "TV Series" | "Anime" | "Game" | "Character" | "Actor" | "Artwork" | "Product" | "Landmark" | "Object",
      "rationale": "Why this matches the picture",
      "confidence": 0.0 to 1.0
    }
  ],
  "verification_queries": ["2 to 4 clean search queries to verify on TMDB/Wikipedia/Web"],
  "clue_tokens": ["4 to 10 key names, titles, actors, years, or traits"],
  "follow_up_suggestions": ["2 to 3 short follow-up searches the user can tap"]
}
''';

    final parts = <Map<String, dynamic>>[
      {'text': prompt},
    ];

    if (imageBytes != null && imageBytes.isNotEmpty) {
      final prepared = _prepareImageForVision(imageBytes);
      parts.add({
        'inlineData': {
          'mimeType': prepared.$1,
          'data': base64Encode(prepared.$2),
        },
      });
    }

    final parsed = await _postJsonParts(
      apiKey: cleanKey,
      parts: parts,
      maxOutputTokens: 1600,
      temperature: 0.15,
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
                ((item['confidence'] as num?)?.toDouble() ?? 0.6).clamp(0.0, 1.0),
          ),
        );
      }
    }

    final conflictSummaryRaw = (parsed['conflict_summary'] as String? ?? '').trim();
    final fileEntityRaw = (parsed['file_entity_summary'] as String? ?? '').trim();
    final textQueryRaw = (parsed['text_query_summary'] as String? ?? '').trim();

    return VisualIdentificationResult(
      detectedIntent: (parsed['detected_intent'] as String? ?? 'general_memory').trim(),
      subjectSummary: (parsed['subject_summary'] as String? ?? '').trim(),
      directAnswer: (parsed['direct_answer'] as String? ?? '').trim(),
      explanation: (parsed['explanation'] as String? ?? '').trim(),
      confidence: ((parsed['confidence'] as num?)?.toDouble() ?? 0.65).clamp(0.0, 1.0),
      candidates: candidates,
      verificationQueries:
          List<String>.from(parsed['verification_queries'] as List? ?? const [])
              .where((q) => q.trim().isNotEmpty)
              .take(4)
              .toList(),
      clueTokens: List<String>.from(parsed['clue_tokens'] as List? ?? const [])
          .where((c) => c.trim().isNotEmpty)
          .take(10)
          .toList(),
      followUpSuggestions:
          List<String>.from(parsed['follow_up_suggestions'] as List? ?? const [])
              .where((s) => s.trim().isNotEmpty)
              .take(3)
              .toList(),
      hasInputConflict: (parsed['has_input_conflict'] as bool?) ?? false,
      conflictSummary: conflictSummaryRaw.isEmpty ? null : conflictSummaryRaw,
      fileEntitySummary: fileEntityRaw.isEmpty ? null : fileEntityRaw,
      textQuerySummary: textQueryRaw.isEmpty ? null : textQueryRaw,
    );
  }

  /// Downscales large images to <= 1024px JPEG so Vision payloads stay fast & sharp.
  (String, Uint8List) _prepareImageForVision(Uint8List bytes) {
    try {
      final decoded = img.decodeImage(bytes);
      if (decoded != null) {
        final maxDim = decoded.width > decoded.height ? decoded.width : decoded.height;
        final resized = maxDim > 1024
            ? img.copyResize(
                decoded,
                width: decoded.width >= decoded.height ? 1024 : null,
                height: decoded.height > decoded.width ? 1024 : null,
              )
            : decoded;
        final jpg = Uint8List.fromList(img.encodeJpg(resized, quality: 84));
        return ('image/jpeg', jpg);
      }
    } catch (_) {}

    // Fallback MIME sniffing if pure-Dart image package cannot decode (e.g. AVIF / HEIC)
    if (bytes.length >= 12 &&
        bytes[4] == 0x66 &&
        bytes[5] == 0x74 &&
        bytes[6] == 0x79 &&
        bytes[7] == 0x70) {
      final brand = String.fromCharCodes(bytes.sublist(8, 12)).toLowerCase();
      if (brand.contains('avif') || brand.contains('avis')) {
        return ('image/avif', bytes);
      }
      if (brand.contains('heic') || brand.contains('heix') || brand.contains('mif1')) {
        return ('image/heic', bytes);
      }
    }
    if (bytes.length >= 4 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return ('image/png', bytes);
    }
    if (bytes.length >= 4 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46) {
      return ('image/webp', bytes);
    }
    return ('image/jpeg', bytes);
  }

  Future<Map<String, dynamic>?> _postJsonPrompt({
    required String apiKey,
    required String prompt,
    required int maxOutputTokens,
    required double temperature,
    CancelToken? cancelToken,
  }) {
    return _postJsonParts(
      apiKey: apiKey,
      parts: [
        {'text': prompt},
      ],
      maxOutputTokens: maxOutputTokens,
      temperature: temperature,
      cancelToken: cancelToken,
    );
  }

  Future<Map<String, dynamic>?> _postJsonParts({
    required String apiKey,
    required List<Map<String, dynamic>> parts,
    required int maxOutputTokens,
    required double temperature,
    CancelToken? cancelToken,
  }) async {
    final payload = {
      'contents': [
        {
          'role': 'user',
          'parts': parts,
        },
      ],
      'generationConfig': {
        'temperature': temperature,
        'maxOutputTokens': maxOutputTokens,
        'responseMimeType': 'application/json',
      },
    };

    try {
      final resp = await _sendGenerateContent(
        apiKey: apiKey,
        payload: payload,
        cancelToken: cancelToken,
      );
      final map = resp.data is Map
          ? Map<String, dynamic>.from(resp.data as Map)
          : jsonDecode(resp.data.toString()) as Map<String, dynamic>;

      final candidates = map['candidates'] as List?;
      if (candidates == null || candidates.isEmpty) return null;
      final content = (candidates.first as Map)['content'] as Map?;
      final respParts = content?['parts'] as List?;
      if (respParts == null || respParts.isEmpty) return null;

      var rawText = ((respParts.first as Map)['text'] as String? ?? '').trim();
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

  /// Calls Google AI Studio `generativelanguage.googleapis.com` across the
  /// active model fallback chain so 404/429/503 responses automatically retry
  /// the next available Gemini multimodal model.
  Future<Response<dynamic>> _sendGenerateContent({
    required String apiKey,
    required Map<String, dynamic> payload,
    CancelToken? cancelToken,
  }) async {
    DioException? lastError;
    for (final model in _modelFallbackChain) {
      if (cancelToken?.isCancelled ?? false) break;
      try {
        return await _client.dio.post<dynamic>(
          '$_aiStudioBase/$model:generateContent',
          queryParameters: {'key': apiKey},
          data: payload,
          options: Options(
            receiveTimeout: const Duration(seconds: 20),
            sendTimeout: const Duration(seconds: 15),
          ),
          cancelToken: cancelToken,
        );
      } on DioException catch (e) {
        lastError = e;
        final code = e.response?.statusCode;
        // Retry next model on model unavailable / overloaded / rate-limited
        if (code == 404 || code == 429 || code == 500 || code == 503 || code == 504) {
          continue;
        }
        rethrow;
      }
    }
    if (lastError != null) throw lastError;
    throw DioException(
      requestOptions: RequestOptions(path: _aiStudioBase),
      message: 'No available Gemini model responded.',
    );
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
      final resp = await _sendGenerateContent(
        apiKey: cleanKey,
        payload: {
          'contents': [
            {
              'role': 'user',
              'parts': [
                {'text': 'Reply with OK'},
              ],
            },
          ],
          'generationConfig': {'maxOutputTokens': 8},
        },
      );
      sw.stop();
      if (resp.statusCode == 200) {
        return ProviderPingResult(
          success: true,
          latencyMs: sw.elapsedMilliseconds,
          message: 'Gemini Vision & Agent verified (${sw.elapsedMilliseconds}ms)',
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
