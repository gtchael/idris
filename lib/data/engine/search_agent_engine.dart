import 'package:dio/dio.dart';

import '../../core/utils/cross_modal_conflict.dart';
import '../../domain/models/agent_report.dart';
import '../../domain/models/extracted_artifact.dart';
import '../../domain/models/fused_result.dart';
import '../../domain/models/search_modality.dart';
import '../../domain/models/search_request.dart';
import '../providers/keyed/gemini_planner_provider.dart';

/// Orchestrates the multi-step Idris Reverse-Search Detective Agent:
/// 1. Understands natural-language descriptions & generates candidate leads
/// 2. Evaluates Round 1 results & decides on adaptive Round 2 verification/pivots
/// 3. Verifies candidates & synthesizes an evidence-backed final verdict
class SearchAgentEngine {
  final GeminiPlannerProvider _geminiPlanner;

  SearchAgentEngine(this._geminiPlanner);

  static String? buildExtraContext(SearchRequest request) {
    final parts = <String>[];
    final a = request.artifact;
    if (a.ocrText != null && a.ocrText!.trim().isNotEmpty) {
      parts.add('Extracted OCR text: ${a.ocrText!.trim()}');
    }
    if (a.documentMetadata?.title != null &&
        a.documentMetadata!.title!.trim().isNotEmpty) {
      parts.add('Document title: ${a.documentMetadata!.title!.trim()}');
    }
    if (a.documentMetadata != null &&
        a.documentMetadata!.distinctiveSentences.isNotEmpty) {
      parts.add(
        'Document excerpt: ${a.documentMetadata!.distinctiveSentences.first}',
      );
    }
    if (a.fileName != null && a.fileName!.isNotEmpty) {
      parts.add('Attached file: ${a.fileName}');
    }
    if (parts.isEmpty) return null;
    return parts.join('\n');
  }

  AgentReport createInitialVisualThinkingReport({
    required String rawQuery,
    required bool willUseGemini,
  }) {
    return AgentReport(
      usedAiAgent: willUseGemini,
      agentEngine: willUseGemini
          ? 'Gemini 2.5 Flash Visual Detective'
          : 'Idris Visual Consensus Detective',
      understoodIntent: rawQuery.trim().isNotEmpty
          ? 'Identifying picture with note "${rawQuery.trim()}"…'
          : 'Scanning picture across reverse-image engines & Vision AI…',
      isThinking: true,
      statusMessage:
          'Stage 1: Matching pixels via Lens, Reverse Image, Yandex, Cloud Vision & trace.moe…',
      traceSteps: const [
        AgentTraceStep(
          stage: 'understanding',
          title: 'Visual reverse-image sweep (Stage 1)',
          detail:
              'Scanning exact matches, movie stills, web entities, and anime frames across visual engines.',
        ),
      ],
    );
  }

  /// Collects and frequency-ranks all entity/tag labels surfaced by Stage 1
  /// visual search engines (Cloud Vision, Google Lens, Reverse Image, Yandex).
  static List<String> collectVisualEntities(List<FusedResult> results) {
    final scores = <String, int>{};
    final canonicalLabel = <String, String>{};

    void record(String raw, int weight) {
      final clean = raw.trim();
      if (clean.length < 2 || clean.length > 80) return;
      final lower = clean.toLowerCase();
      if (lower == 'image' ||
          lower == 'photo' ||
          lower == 'screenshot' ||
          lower == 'picture' ||
          lower == 'film' ||
          lower == 'movie' ||
          lower == 'television') {
        return;
      }
      canonicalLabel.putIfAbsent(lower, () => clean);
      scores[lower] = (scores[lower] ?? 0) + weight;
    }

    for (final r in results.take(15)) {
      final rawEntities = r.extraMetadata['visual_entities'];
      if (rawEntities is List) {
        for (int i = 0; i < rawEntities.length; i++) {
          final label = rawEntities[i]?.toString() ?? '';
          record(label, i == 0 ? 3 : 1);
        }
      }
      if (r.title.contains('(Visual Entity Match)')) {
        record(r.title.replaceAll('(Visual Entity Match)', ''), 4);
      }
    }

    final sorted = scores.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return sorted.map((e) => canonicalLabel[e.key]!).take(15).toList();
  }

  /// Stage 2 of Visual Detective: sends both the image pixels AND Stage 1
  /// reverse-image matches/entities to Gemini 2.5 Flash Vision (with offline
  /// entity-mining fallback) to produce grounded candidate titles for TMDB/Wikipedia.
  Future<({
    AgentReport report,
    DescriptionSearchPlan? verificationPlan,
    VisualIdentificationResult? visionResult,
  })> analyzeVisualEvidence({
    required AgentReport current,
    required SearchRequest request,
    required List<FusedResult> stageOneResults,
    required String? geminiApiKey,
    required bool geminiEnabled,
    CancelToken? cancelToken,
  }) async {
    final sw = Stopwatch()..start();
    final visualEntities = collectVisualEntities(stageOneResults);

    VisualIdentificationResult? vision;
    if (geminiEnabled &&
        geminiApiKey != null &&
        geminiApiKey.trim().isNotEmpty) {
      vision = await _geminiPlanner.identifyVisualFromEvidence(
        imageBytes: request.effectiveImageBytes,
        visualSearchResults: stageOneResults,
        visualEntitiesAndTags: visualEntities,
        apiKey: geminiApiKey,
        userPrompt: request.rawQuery,
        ocrText: request.artifact.ocrText,
        cancelToken: cancelToken,
      );
    }
    sw.stop();

    if (vision != null &&
        (vision.directAnswer.isNotEmpty || vision.candidates.isNotEmpty)) {
      final candidateNames = vision.candidates.map((c) => c.name).toList();
      final queries = <String>{
        ...candidateNames,
        ...vision.verificationQueries,
      }.where((q) => q.trim().isNotEmpty).take(5).toList();

      final plan = DescriptionSearchPlan(
        detectedIntent: vision.detectedIntent,
        usedAiPlanner: true,
        plannerEngine: 'Gemini 2.5 Flash Vision + Web Grounding',
        exactDorkQueries: queries,
        semanticQuery: candidateNames.isNotEmpty
            ? candidateNames.first
            : vision.directAnswer,
        clueTokens: vision.clueTokens.isNotEmpty
            ? vision.clueTokens
            : candidateNames,
        targetSubreddits: const ['tipofmytongue', 'HelpMeFind'],
        extractedYears: const [],
        interpretedMeaning: vision.subjectSummary.isNotEmpty
            ? vision.subjectSummary
            : vision.directAnswer,
        candidateNames: candidateNames,
        verificationQueries: queries,
        candidates: vision.candidates,
      );

      final aiConflict = vision.hasInputConflict;
      final fallbackConflict = !aiConflict && request.rawQuery.trim().isNotEmpty
          ? CrossModalConflictAnalyzer.analyzeIdentifiedSubjectAgainstText(
              fileModality: request.artifact.inferredFileModality ?? request.modality,
              identifiedFileSubject: vision.directAnswer.isNotEmpty
                  ? vision.directAnswer
                  : (candidateNames.isNotEmpty ? candidateNames.first : vision.subjectSummary),
              fileEvidenceLabels: [
                ...candidateNames,
                ...vision.clueTokens,
                ...visualEntities,
              ],
              rawQuery: request.rawQuery,
            )
          : CrossModalConflictResult.none;

      final hasConflict = aiConflict || fallbackConflict.hasConflict;
      final conflictSummary = aiConflict
          ? (vision.conflictSummary ??
              'The attached ${request.modality.pillLabel} (${vision.directAnswer}) does not match your typed prompt ("${request.rawQuery.trim()}").')
          : fallbackConflict.reason;
      final fileEntitySummary = aiConflict
          ? (vision.fileEntitySummary ??
              '${request.modality.pillLabel}: ${vision.directAnswer.isNotEmpty ? vision.directAnswer : vision.subjectSummary}')
          : fallbackConflict.fileSummary;
      final textQuerySummary = aiConflict
          ? (vision.textQuerySummary ?? request.rawQuery.trim())
          : fallbackConflict.textSummary;

      final steps = [
        ...current.traceSteps,
        AgentTraceStep(
          stage: 'hypothesizing',
          title: hasConflict
              ? 'Detected file-vs-text mismatch during Gemini Vision inspection'
              : 'Cross-checked picture with Gemini Vision + reverse-image hits',
          detail: hasConflict
              ? (conflictSummary ??
                  'Attached media depicts ${vision.directAnswer}, which differs from the typed prompt.')
              : (vision.subjectSummary.isNotEmpty
                  ? vision.subjectSummary
                  : 'Identified ${vision.directAnswer} using visual inspection and ${stageOneResults.length} web matches.'),
          queries: queries,
          durationMs: sw.elapsedMilliseconds,
        ),
      ];

      final updated = current.copyWith(
        usedAiAgent: true,
        agentEngine: 'Gemini 2.5 Flash Visual Detective',
        understoodIntent: vision.subjectSummary.isNotEmpty
            ? vision.subjectSummary
            : vision.directAnswer,
        directAnswer: vision.directAnswer.isNotEmpty ? vision.directAnswer : null,
        answerExplanation:
            vision.explanation.isNotEmpty ? vision.explanation : null,
        answerConfidence: vision.confidence,
        candidates: vision.candidates,
        traceSteps: steps,
        followUpSuggestions: vision.followUpSuggestions,
        totalRounds: 2,
        hasInputConflict: hasConflict,
        conflictSummary: conflictSummary,
        fileEntitySummary: fileEntitySummary,
        textQuerySummary: textQuerySummary,
        statusMessage: queries.isNotEmpty
            ? 'Stage 2: Verifying "${queries.first}" on TMDB, Wikipedia & Web…'
            : 'Finalizing visual verdict…',
      );

      return (report: updated, verificationPlan: plan, visionResult: vision);
    }

    // Offline / keyless fallback: use Stage 1 consensus entities & tags
    if (visualEntities.isNotEmpty) {
      final offlineConflict = request.rawQuery.trim().isNotEmpty
          ? CrossModalConflictAnalyzer.analyzeIdentifiedSubjectAgainstText(
              fileModality: request.artifact.inferredFileModality ?? request.modality,
              identifiedFileSubject: visualEntities.first,
              fileEvidenceLabels: visualEntities,
              rawQuery: request.rawQuery,
            )
          : CrossModalConflictResult.none;

      final fallbackCandidates = visualEntities.take(3).map((name) {
        return AgentCandidateHypothesis(
          name: name,
          kind: 'Visual Entity',
          rationale: 'Detected across reverse-image engines',
          confidence: 0.68,
        );
      }).toList();

      final plan = DescriptionSearchPlan(
        detectedIntent: 'movie_tv',
        usedAiPlanner: false,
        plannerEngine: 'Visual Entity Consensus',
        exactDorkQueries: visualEntities.take(3).toList(),
        semanticQuery: visualEntities.first,
        clueTokens: visualEntities.take(6).toList(),
        targetSubreddits: const ['tipofmytongue'],
        extractedYears: const [],
        interpretedMeaning: 'Detected visual entity: ${visualEntities.first}',
        candidateNames: visualEntities.take(3).toList(),
        verificationQueries: visualEntities.take(3).toList(),
        candidates: fallbackCandidates,
      );

      final steps = [
        ...current.traceSteps,
        AgentTraceStep(
          stage: 'hypothesizing',
          title: offlineConflict.hasConflict
              ? 'Detected visual-vs-text mismatch from Stage 1 entities'
              : 'Extracted visual entity labels from reverse-image hits',
          detail: offlineConflict.hasConflict
              ? (offlineConflict.reason ??
                  'Top detected entity (${visualEntities.first}) differs from typed text.')
              : 'Top detected entities: ${visualEntities.take(4).join(', ')}.',
          queries: visualEntities.take(3).toList(),
          durationMs: sw.elapsedMilliseconds,
        ),
      ];

      final updated = current.copyWith(
        understoodIntent: 'Visual match leads: ${visualEntities.take(3).join(', ')}',
        candidates: fallbackCandidates,
        traceSteps: steps,
        totalRounds: 2,
        hasInputConflict: offlineConflict.hasConflict,
        conflictSummary: offlineConflict.reason,
        fileEntitySummary: offlineConflict.fileSummary,
        textQuerySummary: offlineConflict.textSummary,
        statusMessage:
            'Stage 2: Verifying "${visualEntities.first}" on TMDB & Wikipedia…',
      );
      return (report: updated, verificationPlan: plan, visionResult: null);
    }

    return (report: current, verificationPlan: null, visionResult: null);
  }

  /// Finalizes the Visual Detective report after Stage 2 (TMDB / Wikipedia / Web)
  /// verification completes, prioritizing authoritative verified URLs.
  AgentReport finalizeVisualReport({
    required AgentReport current,
    required VisualIdentificationResult? visionResult,
    required List<FusedResult> allResults,
    required int totalRounds,
  }) {
    final verifiedCandidates =
        _verifyCandidatesAgainstHits(current.candidates, allResults);

    final candidateLowers = verifiedCandidates
        .map((c) => c.name.trim().toLowerCase())
        .where((n) => n.length >= 2)
        .toList();

    // Rank authoritative URLs matching the identified title (TMDB, Wikipedia, IMDb, AniList)
    final verifiedUrls = <String>[];
    final authoritativeDomains = [
      'themoviedb.org',
      'imdb.com',
      'wikipedia.org',
      'anilist.co',
      'myanimelist.net',
      'steampowered.com',
    ];

    for (final r in allResults) {
      if (r.isSpamDemoted) continue;
      final titleLower = r.title.toLowerCase();
      final matchesCand = candidateLowers.any((c) => titleLower.contains(c));
      final isAuthDomain = authoritativeDomains.any((d) => r.domain.contains(d));
      if (matchesCand && isAuthDomain) {
        verifiedUrls.add(r.canonicalUrl);
      }
    }
    for (final r in allResults) {
      if (r.isSpamDemoted || verifiedUrls.contains(r.canonicalUrl)) continue;
      final titleLower = r.title.toLowerCase();
      if (candidateLowers.any((c) => titleLower.contains(c))) {
        verifiedUrls.add(r.canonicalUrl);
      }
      if (verifiedUrls.length >= 6) break;
    }

    final primaryUrl = verifiedUrls.isNotEmpty
        ? verifiedUrls.first
        : (allResults.isNotEmpty ? allResults.first.canonicalUrl : null);

    final topNonSpam = allResults.where((r) => !r.isSpamDemoted).toList();
    final fallbackHit = topNonSpam.isNotEmpty
        ? topNonSpam.first
        : (allResults.isNotEmpty ? allResults.first : null);

    final directAnswer = (visionResult != null &&
            visionResult.directAnswer.trim().isNotEmpty)
        ? visionResult.directAnswer.trim()
        : (current.directAnswer ??
            fallbackHit?.title.replaceAll(' — Wikipedia', '').trim() ??
            'No definitive visual match found');

    final explanation = (visionResult != null &&
            visionResult.explanation.trim().isNotEmpty)
        ? visionResult.explanation.trim()
        : (current.answerExplanation ??
            (fallbackHit != null
                ? 'Top visual match from ${fallbackHit.matchedByProviderNames.join(', ')} (${fallbackHit.confidenceScore.toStringAsFixed(0)}% confidence).'
                : 'Try cropping closely onto the main character, poster, or object and running Deep Dive again.'));

    final confidence = visionResult != null
        ? (verifiedUrls.isNotEmpty
            ? (visionResult.confidence + 0.08).clamp(0.0, 0.98)
            : visionResult.confidence)
        : (fallbackHit != null
            ? (fallbackHit.confidenceScore / 100.0).clamp(0.25, 0.95)
            : 0.0);

    final steps = [
      ...current.traceSteps,
      AgentTraceStep(
        stage: 'synthesizing',
        title: 'Verified visual match & synthesized verdict',
        detail:
            'Cross-checked ${allResults.length} visual & database results (${verifiedUrls.length} authoritative match(es) linked).',
      ),
    ];

    return current.copyWith(
      directAnswer: directAnswer,
      answerExplanation: explanation,
      answerConfidence: confidence,
      primaryVerifiedUrl: primaryUrl,
      candidates: verifiedCandidates,
      traceSteps: steps,
      agentVerifiedUrls: verifiedUrls,
      totalRounds: totalRounds,
      isThinking: false,
      clearStatusMessage: true,
    );
  }

  AgentReport createInitialThinkingReport({
    required String rawQuery,
    required bool willUseGemini,
  }) {
    return AgentReport(
      usedAiAgent: willUseGemini,
      agentEngine: willUseGemini
          ? 'Gemini 2.5 Flash Detective Agent'
          : 'Idris Heuristic Detective Agent (Keyless)',
      understoodIntent: rawQuery.trim().isNotEmpty
          ? 'Analyzing what you mean by "${rawQuery.trim()}"…'
          : 'Analyzing multimodal clues…',
      isThinking: true,
      statusMessage: willUseGemini
          ? 'Understanding intent & generating candidate leads with Gemini…'
          : 'Deconstructing clues & building multi-angle detective queries…',
      traceSteps: const [
        AgentTraceStep(
          stage: 'understanding',
          title: 'Reading your description',
          detail:
              'Interpreting meaning, medium, era, and distinctive clues instead of literal keywords.',
        ),
      ],
    );
  }

  AgentReport applyPlan({
    required AgentReport current,
    required DescriptionSearchPlan plan,
    required int durationMs,
  }) {
    final steps = [...current.traceSteps];
    final queries = <String>{
      ...plan.candidateNames,
      ...plan.verificationQueries,
      ...plan.exactDorkQueries,
    }.take(6).toList();

    final candidateSummary = plan.candidates.isNotEmpty
        ? 'Hypothesized ${plan.candidates.length} candidate leads: ${plan.candidates.map((c) => c.name).join(', ')}.'
        : 'Generated ${queries.length} targeted verification & dork queries (${plan.intentDisplayLabel}).';

    steps.add(
      AgentTraceStep(
        stage: 'hypothesizing',
        title: plan.usedAiPlanner
            ? 'Understood intent & hypothesized leads'
            : 'Mapped clues & detective angles',
        detail: candidateSummary,
        queries: queries,
        durationMs: durationMs,
      ),
    );

    return current.copyWith(
      usedAiAgent: plan.usedAiPlanner,
      agentEngine: plan.usedAiPlanner
          ? 'Gemini 2.5 Flash Detective Agent'
          : 'Idris Heuristic Detective Agent (Keyless)',
      understoodIntent:
          (plan.interpretedMeaning != null && plan.interpretedMeaning!.isNotEmpty)
              ? plan.interpretedMeaning!
              : plan.semanticQuery,
      candidates: plan.candidates,
      traceSteps: steps,
      statusMessage: 'Dispatching Round 1 verification across search engines…',
    );
  }

  /// Decides whether Round 2 is worthwhile and returns pivoted queries + new
  /// candidate hypotheses if needed.
  Future<AgentRefinementDecision?> planAdaptiveRound2({
    required SearchRequest request,
    required DescriptionSearchPlan plan,
    required List<FusedResult> roundOneResults,
    required String? geminiApiKey,
    required bool geminiEnabled,
    CancelToken? cancelToken,
  }) async {
    final hasStrongConsensus = roundOneResults.where((r) {
          return !r.isSpamDemoted &&
              (r.consensusCount >= 2 || r.confidenceScore >= 78);
        }).length >=
        2;

    final matchesTopCandidate = plan.candidateNames.isNotEmpty &&
        roundOneResults.take(3).any(
              (r) => plan.candidateNames.any(
                (c) => r.title.toLowerCase().contains(c.toLowerCase()),
              ),
            );

    // Fast Sweep skips Round 2 if Round 1 already hit solid consensus or candidate confirmation
    if (request.depth == SearchDepth.fastSweep &&
        (hasStrongConsensus || matchesTopCandidate)) {
      return null;
    }

    if (geminiEnabled &&
        geminiApiKey != null &&
        geminiApiKey.trim().isNotEmpty) {
      // Avoid extra latency if Round 1 already strongly verified top candidate
      if (hasStrongConsensus && matchesTopCandidate) {
        return const AgentRefinementDecision(
          needsRefinement: false,
          reason:
              'Round 1 already cross-verified the top candidate across multiple engines.',
        );
      }

      final aiDecision = await _geminiPlanner.planRefinementRound(
        description: request.rawQuery,
        initialPlan: plan,
        roundOneResults: roundOneResults,
        apiKey: geminiApiKey,
        cancelToken: cancelToken,
      );
      if (aiDecision != null) return aiDecision;
    }

    // Offline / keyless Round 2: mine solved Reddit posts & Wikipedia entities
    final mined = _mineCandidatesFromRoundOne(
      roundOneResults,
      existingCandidates: plan.candidateNames,
    );
    if (mined.isEmpty && roundOneResults.length >= 4) {
      return const AgentRefinementDecision(
        needsRefinement: false,
        reason: 'Round 1 returned sufficient multi-engine hits.',
      );
    }

    final queries = <String>{
      ...mined.map((c) => c.name),
      if (mined.isEmpty && plan.exactDorkQueries.isNotEmpty)
        ...plan.exactDorkQueries.take(2),
    }.take(3).toList();

    if (queries.isEmpty) return null;

    return AgentRefinementDecision(
      needsRefinement: true,
      reason: mined.isNotEmpty
          ? 'Discovered ${mined.length} potential title lead(s) in Round 1 discussions — verifying directly.'
          : 'Round 1 hits were sparse — broadening with precision dork queries.',
      pivotedQueries: queries,
      newCandidates: mined,
    );
  }

  /// Extracts potential real-world titles/answers from Round 1 hits (especially
  /// Reddit `[Solved]` threads and Wikipedia pages) when running offline/keyless.
  List<AgentCandidateHypothesis> _mineCandidatesFromRoundOne(
    List<FusedResult> results, {
    required List<String> existingCandidates,
  }) {
    final existingLower = existingCandidates.map((e) => e.toLowerCase()).toSet();
    final counts = <String, int>{};
    final sourceUrl = <String, String>{};

    final solvedPatterns = [
      RegExp(
        r'\b(?:solved|it is|it’s|its|movie is|song is|book is|game is|called|title is)[:\s]+"?([A-Z][A-Za-z0-9\s\-\:&]{2,40})"?',
      ),
      RegExp(r'"([A-Z][^"]{2,42})"'),
    ];

    for (final r in results.take(10)) {
      // 1. Wikipedia exact page titles
      if (r.domain.contains('wikipedia.org') &&
          r.title.contains(' — Wikipedia')) {
        final clean = r.title.replaceAll(' — Wikipedia', '').trim();
        if (clean.length >= 3 && !existingLower.contains(clean.toLowerCase())) {
          counts[clean] = (counts[clean] ?? 0) + 2;
          sourceUrl[clean] ??= r.canonicalUrl;
        }
      }

      // 2. Solved Reddit / forum titles & snippets
      final combined = '${r.title} ${r.snippet}';
      for (final pat in solvedPatterns) {
        for (final m in pat.allMatches(combined)) {
          final cand = (m.group(1) ?? '').trim();
          if (cand.length < 3 ||
              cand.split(' ').length > 6 ||
              existingLower.contains(cand.toLowerCase())) {
            continue;
          }
          counts[cand] = (counts[cand] ?? 0) +
              (r.title.toLowerCase().contains('solved') ? 3 : 1);
          sourceUrl[cand] ??= r.canonicalUrl;
        }
      }
    }

    final sorted = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return sorted.take(3).map((e) {
      return AgentCandidateHypothesis(
        name: e.key,
        kind: 'Mined Lead',
        rationale: 'Surfaced in Round 1 search evidence',
        confidence: (0.45 + (e.value * 0.1)).clamp(0.45, 0.8),
        verifiedBySearch: true,
        verifiedUrl: sourceUrl[e.key],
      );
    }).toList();
  }

  /// Cross-checks candidate names against retrieved results and produces the
  /// final grounded [AgentReport] (via Gemini when configured, or offline synthesis).
  Future<AgentReport> finalizeReport({
    required AgentReport current,
    required SearchRequest request,
    required DescriptionSearchPlan plan,
    required List<AgentCandidateHypothesis> allCandidates,
    required List<FusedResult> fusedResults,
    required int totalRounds,
    required String? geminiApiKey,
    required bool geminiEnabled,
    CrossModalConflictResult? inputConflict,
    CancelToken? cancelToken,
  }) async {
    final sw = Stopwatch()..start();

    // Also detect post-search audio/document conflicts (e.g. AudD identified a
    // real song inside the attached MP3 that differs from the user's typed text)
    CrossModalConflictResult effectiveConflict =
        inputConflict ?? CrossModalConflictResult.none;
    if (!effectiveConflict.hasConflict &&
        request.artifact.hasAnyAttachment &&
        request.rawQuery.trim().isNotEmpty) {
      final auddHits = fusedResults
          .where((r) => r.matchedByProviders.contains('audd'))
          .toList();
      if (auddHits.isNotEmpty) {
        final topAudio = auddHits.first;
        effectiveConflict =
            CrossModalConflictAnalyzer.analyzeIdentifiedSubjectAgainstText(
          fileModality: SearchModality.audio,
          identifiedFileSubject: topAudio.title,
          fileEvidenceLabels: [
            topAudio.title,
            if (topAudio.authorOrCreator != null) topAudio.authorOrCreator!,
            topAudio.snippet,
          ],
          rawQuery: request.rawQuery,
        );
      }
    }

    final hasConflict = current.hasInputConflict || effectiveConflict.hasConflict;
    final conflictSummary = effectiveConflict.hasConflict
        ? effectiveConflict.reason
        : current.conflictSummary;
    final fileSummary = effectiveConflict.hasConflict
        ? effectiveConflict.fileSummary
        : current.fileEntitySummary;
    final textSummary = effectiveConflict.hasConflict
        ? effectiveConflict.textSummary
        : current.textQuerySummary;

    if (geminiEnabled &&
        geminiApiKey != null &&
        geminiApiKey.trim().isNotEmpty &&
        fusedResults.isNotEmpty) {
      final synthesis = await _geminiPlanner.synthesizeAndVerify(
        description: request.rawQuery,
        plan: plan,
        candidates: allCandidates,
        results: fusedResults,
        apiKey: geminiApiKey,
        cancelToken: cancelToken,
      );
      sw.stop();

      if (synthesis != null) {
        final mergedCandidates = synthesis.verifiedCandidates.isNotEmpty
            ? synthesis.verifiedCandidates
            : _verifyCandidatesAgainstHits(allCandidates, fusedResults);

        final steps = [
          ...current.traceSteps,
          AgentTraceStep(
            stage: 'synthesizing',
            title: 'Verified matches & synthesized verdict',
            detail:
                'Cross-checked ${fusedResults.length} retrieved results against your description clues.',
            durationMs: sw.elapsedMilliseconds,
          ),
        ];

        return current.copyWith(
          usedAiAgent: true,
          agentEngine: 'Gemini 2.5 Flash Detective Agent',
          directAnswer: synthesis.directAnswer,
          answerExplanation: synthesis.explanation,
          answerConfidence: synthesis.confidence,
          primaryVerifiedUrl: synthesis.primaryVerifiedUrl,
          candidates: mergedCandidates,
          traceSteps: steps,
          followUpSuggestions: synthesis.followUpSuggestions,
          agentVerifiedUrls: synthesis.rankedMatchingUrls,
          totalRounds: totalRounds,
          isThinking: false,
          clearStatusMessage: true,
          hasInputConflict: hasConflict,
          conflictSummary: conflictSummary,
          fileEntitySummary: fileSummary,
          textQuerySummary: textSummary,
        );
      }
    }

    // Offline / keyless grounded synthesis
    sw.stop();
    final verifiedCandidates =
        _verifyCandidatesAgainstHits(allCandidates, fusedResults);
    final nonSpam = fusedResults.where((r) => !r.isSpamDemoted).toList();
    final topHit = nonSpam.isNotEmpty
        ? nonSpam.first
        : (fusedResults.isNotEmpty ? fusedResults.first : null);

    String? directAnswer;
    String? explanation;
    double confidence = 0.0;
    String? primaryUrl;

    if (topHit != null) {
      final cleanTitle = topHit.title.replaceAll(' — Wikipedia', '').trim();
      directAnswer = cleanTitle;
      primaryUrl = topHit.canonicalUrl;
      confidence = (topHit.confidenceScore / 100.0).clamp(0.2, 0.95);
      final clueText = topHit.matchedClues.isNotEmpty
          ? 'Matched clues: ${topHit.matchedClues.take(5).join(', ')}.'
          : 'Matched across ${topHit.consensusCount} search engine(s).';
      explanation =
          'Top live hit from ${topHit.matchedByProviderNames.join(', ')} (${topHit.confidenceScore.toStringAsFixed(0)}% score). $clueText';
    } else {
      directAnswer = 'No definitive live match found yet';
      explanation =
          'None of the active engines returned a strong hit for these clues. Try one of the refined angles below or add a free Gemini API key in the Provider Vault for semantic reasoning.';
    }

    final followUps = _buildOfflineFollowUps(
      rawQuery: request.rawQuery,
      plan: plan,
    );

    final steps = [
      ...current.traceSteps,
      AgentTraceStep(
        stage: 'synthesizing',
        title: 'Ranked & summarized live evidence',
        detail:
            'Evaluated ${fusedResults.length} results using BM25 clue overlap and cross-engine consensus.',
        durationMs: sw.elapsedMilliseconds,
      ),
    ];

    return current.copyWith(
      usedAiAgent: false,
      agentEngine: 'Idris Heuristic Detective Agent (Keyless)',
      directAnswer: directAnswer,
      answerExplanation: explanation,
      answerConfidence: confidence,
      primaryVerifiedUrl: primaryUrl,
      candidates: verifiedCandidates,
      traceSteps: steps,
      followUpSuggestions: followUps,
      totalRounds: totalRounds,
      isThinking: false,
      clearStatusMessage: true,
      hasInputConflict: hasConflict,
      conflictSummary: conflictSummary,
      fileEntitySummary: fileSummary,
      textQuerySummary: textSummary,
    );
  }

  List<AgentCandidateHypothesis> _verifyCandidatesAgainstHits(
    List<AgentCandidateHypothesis> candidates,
    List<FusedResult> results,
  ) {
    return candidates.map((cand) {
      if (cand.verifiedBySearch && cand.verifiedUrl != null) return cand;
      final lowerName = cand.name.toLowerCase();
      for (final r in results) {
        if (r.title.toLowerCase().contains(lowerName) ||
            r.snippet.toLowerCase().contains(lowerName)) {
          return cand.copyWith(
            verifiedBySearch: true,
            verifiedUrl: r.canonicalUrl,
            confidence: (cand.confidence + 0.15).clamp(0.0, 0.98),
          );
        }
      }
      return cand;
    }).toList();
  }

  List<String> _buildOfflineFollowUps({
    required String rawQuery,
    required DescriptionSearchPlan plan,
  }) {
    final base = plan.semanticQuery.isNotEmpty ? plan.semanticQuery : rawQuery;
    return [
      if (plan.detectedIntent == 'movie_tv') 'site:reddit.com/r/tipofmytongue $base',
      if (plan.detectedIntent == 'music_audio') '$base lyrics music video',
      '$base wikipedia',
      if (plan.extractedYears.isEmpty) '$base 2010s OR 2000s',
    ].take(3).toList();
  }
}
