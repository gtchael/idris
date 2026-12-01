import 'package:dio/dio.dart';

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
    CancelToken? cancelToken,
  }) async {
    final sw = Stopwatch()..start();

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
