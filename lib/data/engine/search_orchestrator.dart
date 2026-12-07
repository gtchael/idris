import 'dart:async';

import 'package:dio/dio.dart';

import '../../core/network/dio_client.dart';
import '../../core/network/image_relay_service.dart';
import '../../core/storage/local_history_db.dart';
import '../../core/storage/secure_vault_service.dart';
import '../../core/utils/cross_modal_conflict.dart';
import '../../domain/interfaces/search_provider.dart';
import '../../domain/models/agent_report.dart';
import '../../domain/models/extracted_artifact.dart';
import '../../domain/models/provider_result.dart';
import '../../domain/models/provider_status.dart';
import '../../domain/models/search_modality.dart';
import '../../domain/models/search_request.dart';
import '../../domain/models/search_session.dart';
import '../preprocessors/description_planner_service.dart';
import '../preprocessors/text_preprocessor.dart';
import '../providers/provider_registry.dart';
import 'consensus_fusion_engine.dart';
import 'search_agent_engine.dart';

/// Concurrent multimodal fan-out orchestrator with bounded parallelism,
/// multi-step Reverse-Search Detective Agent loop, per-provider 8s timeouts,
/// pHash SQLite cache lookup, and progressive real-time `Stream<SearchSession>`.
class SearchOrchestrator {
  final ProviderRegistry registry;
  final ConsensusFusionEngine fusionEngine;
  final DescriptionPlannerService descriptionPlanner;
  final SearchAgentEngine agentEngine;
  final TextPreprocessor textPreprocessor;
  final ImageRelayService imageRelay;
  final SecureVaultService vault;
  final LocalHistoryDb historyDb;

  SearchOrchestrator({
    required this.registry,
    required this.fusionEngine,
    required this.descriptionPlanner,
    SearchAgentEngine? agentEngine,
    required this.textPreprocessor,
    required this.imageRelay,
    required this.vault,
    required this.historyDb,
  }) : agentEngine = agentEngine ?? SearchAgentEngine(registry.geminiPlanner);

  static const Set<String> _roundTwoEligibleProviderIds = {
    'wikipedia',
    'duckduckgo',
    'reddit',
    'tavily',
    'exa',
    'brave_search',
    'tmdb',
    'open_library',
    'musicbrainz',
  };

  static const Set<String> _visualPrimaryProviderIds = {
    'serpapi_lens',
    'serpapi_reverse_image',
    'serpapi_yandex',
    'google_vision',
    'trace_moe',
    'wikimedia_commons',
  };

  static const List<String> _visualStageTwoVerifierIds = [
    'tmdb',
    'wikipedia',
    'tavily',
    'brave_search',
  ];

  Stream<SearchSession> executeSearch(
    SearchRequest initialRequest, {
    CancelToken? cancelToken,
    bool bypassCache = false,
  }) async* {
    final totalWatch = Stopwatch()..start();

    // 1. Check perceptual hash SQLite cache on repeat Image/Video lookups
    final phash = initialRequest.artifact.perceptualHash;
    if (!bypassCache &&
        phash != null &&
        phash.isNotEmpty &&
        initialRequest.rawQuery.trim().isEmpty) {
      final cached = await historyDb.findCachedByPerceptualHash(
        phash,
        initialRequest.modality,
      );
      if (cached != null &&
          cached.results.isNotEmpty &&
          (!initialRequest.useAgent ||
              (cached.agentReport?.usedAiAgent ?? false))) {
        yield cached;
        return;
      }
    }

    // Always start with clean query-derived analysis so a new prompt never
    // reuses a previous search's searchPlan or textOsint.
    var request = initialRequest.copyWith(
      artifact: initialRequest.artifact.resetDerivedAnalysis(),
    );

    // Load vault keys & toggles
    final allIds = registry.allProviders.map((p) => p.id).toList();
    final apiKeys = await vault.getAllApiKeys(allIds);
    final enabledStates = await vault.getAllEnabledStates(allIds);
    final relayEnabled = await vault.isEphemeralRelayEnabled();
    final imgbbKey = await vault.getImgbbKey();

    final geminiKey = apiKeys['gemini_planner'];
    final geminiEnabled = enabledStates['gemini_planner'] ?? true;
    final hasGeminiKey =
        geminiEnabled && geminiKey != null && geminiKey.trim().isNotEmpty;

    final trimmedQuery = request.rawQuery.trim();
    final preConflict = CrossModalConflictAnalyzer.analyzePreSearch(
      artifact: request.artifact,
      rawQuery: trimmedQuery,
    );

    final attachedModality = request.artifact.inferredFileModality;
    final isVisualSearch = (request.modality == SearchModality.image ||
            request.modality == SearchModality.video ||
            attachedModality == SearchModality.image ||
            attachedModality == SearchModality.video) &&
        (request.effectiveImageBytes != null ||
            request.effectiveImageUrl != null);
    final shouldRunVisualAgent = request.useAgent && isVisualSearch;

    final looksLikeIdentifierOrUrl = trimmedQuery.startsWith('http://') ||
        trimmedQuery.startsWith('https://') ||
        RegExp(r'^10\.\d{4,9}/\S+$').hasMatch(trimmedQuery);
    final hasNonVisualFileWithText = !shouldRunVisualAgent &&
        request.artifact.hasAnyAttachment &&
        trimmedQuery.isNotEmpty;
    final shouldRunAgent = !shouldRunVisualAgent &&
        request.useAgent &&
        ((trimmedQuery.isNotEmpty &&
                !looksLikeIdentifierOrUrl &&
                (request.modality == SearchModality.description ||
                    trimmedQuery.split(RegExp(r'\s+')).length >= 4)) ||
            hasNonVisualFileWithText);

    AgentReport? agentReport;
    if (shouldRunVisualAgent) {
      agentReport = agentEngine.createInitialVisualThinkingReport(
        rawQuery: trimmedQuery,
        willUseGemini: hasGeminiKey,
      );
      if (preConflict.hasConflict) {
        agentReport = agentReport.copyWith(
          hasInputConflict: true,
          conflictSummary: preConflict.reason,
          fileEntitySummary: preConflict.fileSummary,
          textQuerySummary: preConflict.textSummary,
        );
      }
      yield SearchSession(
        id: request.id,
        request: request,
        results: const [],
        providerStatuses: const {},
        agentReport: agentReport,
        isComplete: false,
        totalLatencyMs: totalWatch.elapsedMilliseconds,
        createdAt: request.createdAt,
      );
    } else if (shouldRunAgent) {
      agentReport = agentEngine.createInitialThinkingReport(
        rawQuery: trimmedQuery,
        willUseGemini: hasGeminiKey,
      );
      if (preConflict.hasConflict) {
        agentReport = agentReport.copyWith(
          hasInputConflict: true,
          conflictSummary: preConflict.reason,
          fileEntitySummary: preConflict.fileSummary,
          textQuerySummary: preConflict.textSummary,
        );
      }
      yield SearchSession(
        id: request.id,
        request: request,
        results: const [],
        providerStatuses: const {},
        agentReport: agentReport,
        isComplete: false,
        totalLatencyMs: totalWatch.elapsedMilliseconds,
        createdAt: request.createdAt,
      );
    } else if (preConflict.hasConflict) {
      agentReport = AgentReport(
        usedAiAgent: false,
        agentEngine: 'Idris Cross-Modal Conflict Guard',
        understoodIntent:
            'Detected a mismatch between your attached file and typed prompt.',
        hasInputConflict: true,
        conflictSummary: preConflict.reason,
        fileEntitySummary: preConflict.fileSummary,
        textQuerySummary: preConflict.textSummary,
      );
    }

    // 2. Pre-search query deconstruction / OSINT enrichment
    // If a non-visual file (PDF/Doc/Audio) conflicts with the typed text, plan
    // around the file's actual title/metadata rather than mixing unrelated text.
    final planningQuery = (preConflict.hasConflict &&
            request.artifact.documentMetadata?.title != null &&
            request.artifact.documentMetadata!.title!.trim().isNotEmpty)
        ? request.artifact.documentMetadata!.title!.trim()
        : trimmedQuery;

    if (shouldRunAgent && request.artifact.searchPlan == null) {
      final planWatch = Stopwatch()..start();
      final plan = await descriptionPlanner.buildPlan(
        planningQuery,
        geminiApiKey: geminiKey,
        geminiEnabled: geminiEnabled,
        extraContext: SearchAgentEngine.buildExtraContext(request),
        cancelToken: cancelToken,
      );
      planWatch.stop();
      request = request.copyWith(
        artifact: request.artifact.copyWith(searchPlan: plan),
      );
      if (agentReport != null) {
        agentReport = agentEngine.applyPlan(
          current: agentReport,
          plan: plan,
          durationMs: planWatch.elapsedMilliseconds,
        );
      }
    } else if (request.modality == SearchModality.description &&
        request.artifact.searchPlan == null &&
        trimmedQuery.isNotEmpty) {
      final plan = await descriptionPlanner.buildPlan(
        trimmedQuery,
        geminiApiKey: geminiKey,
        geminiEnabled: geminiEnabled,
        cancelToken: cancelToken,
      );
      request = request.copyWith(
        artifact: request.artifact.copyWith(searchPlan: plan),
      );
    }

    if (request.modality == SearchModality.exactText &&
        request.artifact.textOsint == null &&
        trimmedQuery.isNotEmpty) {
      final osint = textPreprocessor.analyzeText(trimmedQuery);
      request = request.copyWith(
        artifact: request.artifact.copyWith(textOsint: osint.textOsint),
      );
    }

    // 3. Ephemeral Image Relay if URL-based visual engines are active & relay is ON
    final needsUrlRelay = (request.modality == SearchModality.image ||
            request.modality == SearchModality.video) &&
        request.effectiveImageUrl == null &&
        request.effectiveImageBytes != null &&
        relayEnabled &&
        (((enabledStates['serpapi_lens'] ?? true) &&
                (apiKeys['serpapi_lens']?.isNotEmpty ?? false)) ||
            ((enabledStates['serpapi_reverse_image'] ?? true) &&
                (apiKeys['serpapi_reverse_image']?.isNotEmpty ?? false)) ||
            ((enabledStates['serpapi_yandex'] ?? true) &&
                (apiKeys['serpapi_yandex']?.isNotEmpty ?? false)));

    if (needsUrlRelay) {
      final relayFileName = request.modality == SearchModality.video
          ? 'video_keyframe.jpg'
          : (request.artifact.fileName ?? 'query.jpg');
      final uploadedUrl = await imageRelay.uploadEphemeralImage(
        imageBytes: request.effectiveImageBytes!,
        fileName: relayFileName,
        imgbbApiKey: imgbbKey,
        cancelToken: cancelToken,
      );
      if (uploadedUrl != null) {
        request = request.copyWith(
          artifact: request.artifact.copyWith(relayedImageUrl: uploadedUrl),
        );
      }
    }

    // 4. Select active providers for this modality & depth
    final compatibleProviders = registry.allProviders
        .where(
          (p) =>
              p.id != 'gemini_planner' &&
              p.supportedModalities.contains(request.modality),
        )
        .toList();

    final statuses = <String, ProviderRunStatus>{};
    final runnableProviders = <SearchProvider>[];

    for (final provider in compatibleProviders) {
      final isEnabled = enabledStates[provider.id] ?? true;
      final key = apiKeys[provider.id];
      final hasKey = key != null && key.trim().isNotEmpty;

      if (!isEnabled) {
        statuses[provider.id] = ProviderRunStatus(
          providerId: provider.id,
          providerName: provider.name,
          state: EngineRunState.disabled,
          requiresKey: provider.requiresApiKey,
        );
        continue;
      }

      if (provider.requiresApiKey && !hasKey) {
        statuses[provider.id] = ProviderRunStatus(
          providerId: provider.id,
          providerName: provider.name,
          state: EngineRunState.skippedKeyNeeded,
          requiresKey: true,
        );
        continue;
      }

      runnableProviders.add(provider);
    }

    // For pure visual searches, prioritize pixel/URL reverse-image engines first
    // (TMDB & text engines run in Stage 2 once the subject/title is identified)
    if (isVisualSearch) {
      runnableProviders.sort((a, b) {
        final aVis = _visualPrimaryProviderIds.contains(a.id) ? 0 : 1;
        final bVis = _visualPrimaryProviderIds.contains(b.id) ? 0 : 1;
        return aVis.compareTo(bVis);
      });
    }

    // Apply Fast Sweep cap (top 6 fastest active providers) vs Deep Dive (all active)
    List<SearchProvider> selectedProviders = runnableProviders;
    if (request.depth == SearchDepth.fastSweep &&
        runnableProviders.length > 6) {
      final fastEligible = isVisualSearch
          ? runnableProviders
              .where((p) => _visualPrimaryProviderIds.contains(p.id))
              .toList()
          : runnableProviders.where((p) => p.supportsFastSweep).toList();
      selectedProviders = (fastEligible.length >= 6
              ? fastEligible
              : [...fastEligible, ...runnableProviders.where((p) => !fastEligible.contains(p))])
          .take(6)
          .toList();
    }

    for (final p in selectedProviders) {
      statuses[p.id] = ProviderRunStatus(
        providerId: p.id,
        providerName: p.name,
        state: EngineRunState.querying,
        requiresKey: p.requiresApiKey,
      );
    }

    final weights = {
      for (final p in registry.allProviders) p.id: p.trustWeight,
    };

    // Emit initial Radar state immediately
    var currentSession = SearchSession(
      id: request.id,
      request: request,
      results: const [],
      providerStatuses: Map<String, ProviderRunStatus>.from(statuses),
      agentReport: agentReport,
      isComplete: false,
      totalLatencyMs: totalWatch.elapsedMilliseconds,
      createdAt: request.createdAt,
    );
    yield currentSession;

    if (selectedProviders.isEmpty) {
      totalWatch.stop();
      if (agentReport != null) {
        agentReport = agentReport.copyWith(
          isThinking: false,
          directAnswer: 'No search engines active for this modality',
          answerExplanation:
              'Enable at least one search engine in the Provider Vault.',
          clearStatusMessage: true,
        );
      }
      final doneEmpty = currentSession.copyWith(
        agentReport: agentReport,
        isComplete: true,
        totalLatencyMs: totalWatch.elapsedMilliseconds,
      );
      yield doneEmpty;
      return;
    }

    // 5. Round 1 concurrent fan-out with progressive streaming fusion updates
    final accumulatedHits = <ProviderResult>[];
    await for (final snapshot in _runConcurrentFanOut(
      providers: selectedProviders,
      request: request,
      apiKeys: apiKeys,
      weights: weights,
      statuses: statuses,
      accumulatedHits: accumulatedHits,
      agentReport: agentReport,
      totalWatch: totalWatch,
      timeoutSeconds: isVisualSearch ? 15 : 8,
      markCompleteWhenDone: !shouldRunAgent && !shouldRunVisualAgent,
      cancelToken: cancelToken,
    )) {
      currentSession = snapshot;
      yield currentSession;
    }

    // 5b. Grounded Visual Detective Stage 2:
    // Cross-check image pixels + Stage 1 reverse-image hits with Gemini Vision,
    // then verify identified movies/shows/entities against TMDB + Wikipedia + Web.
    if (shouldRunVisualAgent &&
        agentReport != null &&
        !(cancelToken?.isCancelled ?? false)) {
      agentReport = agentReport.copyWith(
        statusMessage: hasGeminiKey
            ? 'Stage 2: Cross-checking image & web evidence with Gemini Vision…'
            : 'Stage 2: Extracting visual consensus entities…',
      );
      currentSession = currentSession.copyWith(agentReport: agentReport);
      yield currentSession;

      final visualAnalysis = await agentEngine.analyzeVisualEvidence(
        current: agentReport,
        request: request,
        stageOneResults: currentSession.results,
        geminiApiKey: geminiKey,
        geminiEnabled: geminiEnabled,
        cancelToken: cancelToken,
      );

      agentReport = visualAnalysis.report;
      final visualPlan = visualAnalysis.verificationPlan;
      int visualRounds = 1;

      if (visualPlan != null &&
          (visualPlan.candidateNames.isNotEmpty ||
              visualPlan.verificationQueries.isNotEmpty) &&
          !(cancelToken?.isCancelled ?? false)) {
        final stage2Ids = <String>[
          ..._visualStageTwoVerifierIds,
          if (visualPlan.detectedIntent == 'book') 'open_library',
          if (visualPlan.detectedIntent == 'music_audio') 'musicbrainz',
        ];
        final stage2Providers = <SearchProvider>[];
        for (final pid in stage2Ids) {
          final prov = registry.byId(pid);
          if (prov == null) continue;
          final isEnabled = enabledStates[pid] ?? true;
          final hasKey =
              !prov.requiresApiKey || (apiKeys[pid]?.trim().isNotEmpty ?? false);
          if (isEnabled && hasKey) {
            stage2Providers.add(prov);
          }
        }

        if (stage2Providers.isNotEmpty) {
          visualRounds = 2;
          request = request.copyWith(
            artifact: request.artifact.copyWith(searchPlan: visualPlan),
          );
          final stage2Request = request.copyWith(
            modality: SearchModality.description,
            rawQuery: visualPlan.semanticQuery,
          );

          for (final p in stage2Providers) {
            statuses[p.id] = ProviderRunStatus(
              providerId: p.id,
              providerName: p.name,
              state: EngineRunState.querying,
              hitCount: statuses[p.id]?.hitCount ?? 0,
              latencyMs: statuses[p.id]?.latencyMs ?? 0,
              requiresKey: p.requiresApiKey,
            );
          }

          currentSession = currentSession.copyWith(
            request: request,
            agentReport: agentReport,
            providerStatuses: Map<String, ProviderRunStatus>.from(statuses),
          );
          yield currentSession;

          await for (final snapshot in _runConcurrentFanOut(
            providers: stage2Providers,
            request: stage2Request,
            apiKeys: apiKeys,
            weights: weights,
            statuses: statuses,
            accumulatedHits: accumulatedHits,
            agentReport: agentReport,
            totalWatch: totalWatch,
            timeoutSeconds: 6,
            markCompleteWhenDone: false,
            cancelToken: cancelToken,
          )) {
            currentSession = snapshot.copyWith(request: request);
            yield currentSession;
          }
        }
      }

      if (!(cancelToken?.isCancelled ?? false)) {
        agentReport = agentEngine.finalizeVisualReport(
          current: agentReport,
          visionResult: visualAnalysis.visionResult,
          allResults: currentSession.results,
          totalRounds: visualRounds,
        );

        final reRanked = fusionEngine.fuseAndRank(
          rawHits: accumulatedHits,
          request: request,
          providerWeights: weights,
          agentVerifiedUrls: agentReport.agentVerifiedUrls,
        );

        currentSession = currentSession.copyWith(
          request: request,
          results: reRanked,
          agentReport: agentReport,
        );
      } else {
        agentReport = agentReport.copyWith(
          isThinking: false,
          clearStatusMessage: true,
        );
        currentSession = currentSession.copyWith(agentReport: agentReport);
      }
    }

    int totalRounds = 1;
    final plan = request.artifact.searchPlan;
    final allCandidates = <AgentCandidateHypothesis>[
      ...?plan?.candidates,
    ];

    // 6. Agent Adaptive Round 2 (observe Round 1 hits -> pivot & verify if helpful)
    if (shouldRunAgent &&
        agentReport != null &&
        plan != null &&
        !(cancelToken?.isCancelled ?? false)) {
      agentReport = agentReport.copyWith(
        statusMessage: 'Inspecting Round 1 evidence for potential pivots…',
      );
      currentSession = currentSession.copyWith(agentReport: agentReport);
      yield currentSession;

      final refineWatch = Stopwatch()..start();
      final refinement = await agentEngine.planAdaptiveRound2(
        request: request,
        plan: plan,
        roundOneResults: currentSession.results,
        geminiApiKey: geminiKey,
        geminiEnabled: geminiEnabled,
        cancelToken: cancelToken,
      );
      refineWatch.stop();

      if (refinement != null &&
          refinement.needsRefinement &&
          refinement.pivotedQueries.isNotEmpty) {
        final round2Providers = selectedProviders
            .where((p) => _roundTwoEligibleProviderIds.contains(p.id))
            .take(5)
            .toList();

        if (round2Providers.isNotEmpty) {
          totalRounds = 2;
          final existingNames =
              allCandidates.map((c) => c.name.toLowerCase()).toSet();
          for (final nc in refinement.newCandidates) {
            if (existingNames.add(nc.name.toLowerCase())) {
              allCandidates.add(nc);
            }
          }

          final updatedSteps = [
            ...agentReport.traceSteps,
            AgentTraceStep(
              stage: 'refining',
              title: 'Refined search angle (Round 2)',
              detail: refinement.reason.isNotEmpty
                  ? refinement.reason
                  : 'Running targeted verification queries on discovered leads.',
              queries: refinement.pivotedQueries,
              durationMs: refineWatch.elapsedMilliseconds,
            ),
          ];

          agentReport = agentReport.copyWith(
            candidates: allCandidates,
            traceSteps: updatedSteps,
            totalRounds: 2,
            statusMessage:
                'Running Round 2 verification on ${refinement.pivotedQueries.first}…',
          );

          final pivotedCandidateNames = <String>{
            ...refinement.newCandidates.map((c) => c.name),
            ...refinement.pivotedQueries,
          }.toList();

          final round2Plan = DescriptionSearchPlan(
            detectedIntent: plan.detectedIntent,
            usedAiPlanner: plan.usedAiPlanner,
            plannerEngine: plan.plannerEngine,
            exactDorkQueries: refinement.pivotedQueries,
            semanticQuery: refinement.pivotedQueries.first,
            clueTokens: plan.clueTokens,
            targetSubreddits: plan.targetSubreddits,
            extractedYears: plan.extractedYears,
            interpretedMeaning: plan.interpretedMeaning,
            candidateNames: pivotedCandidateNames,
            verificationQueries: refinement.pivotedQueries,
            candidates: allCandidates,
          );

          final round2Request = request.copyWith(
            artifact: request.artifact.copyWith(searchPlan: round2Plan),
          );

          for (final p in round2Providers) {
            statuses[p.id] = ProviderRunStatus(
              providerId: p.id,
              providerName: p.name,
              state: EngineRunState.querying,
              hitCount: statuses[p.id]?.hitCount ?? 0,
              latencyMs: statuses[p.id]?.latencyMs ?? 0,
              requiresKey: p.requiresApiKey,
            );
          }

          currentSession = currentSession.copyWith(
            agentReport: agentReport,
            providerStatuses: Map<String, ProviderRunStatus>.from(statuses),
          );
          yield currentSession;

          await for (final snapshot in _runConcurrentFanOut(
            providers: round2Providers,
            request: round2Request,
            apiKeys: apiKeys,
            weights: weights,
            statuses: statuses,
            accumulatedHits: accumulatedHits,
            agentReport: agentReport,
            totalWatch: totalWatch,
            timeoutSeconds: 6,
            markCompleteWhenDone: false,
            cancelToken: cancelToken,
          )) {
            currentSession = snapshot;
            yield currentSession;
          }
        }
      }

      // 7. Final Agent Verification & Synthesis
      if (!(cancelToken?.isCancelled ?? false)) {
        agentReport = agentReport.copyWith(
          statusMessage: 'Verifying matches & synthesizing Detective Verdict…',
        );
        currentSession = currentSession.copyWith(agentReport: agentReport);
        yield currentSession;

        agentReport = await agentEngine.finalizeReport(
          current: agentReport,
          request: request,
          plan: plan,
          allCandidates: allCandidates,
          fusedResults: currentSession.results,
          totalRounds: totalRounds,
          geminiApiKey: geminiKey,
          geminiEnabled: geminiEnabled,
          inputConflict: preConflict,
          cancelToken: cancelToken,
        );

        final reRanked = fusionEngine.fuseAndRank(
          rawHits: accumulatedHits,
          request: request,
          providerWeights: weights,
          agentVerifiedUrls: agentReport.agentVerifiedUrls,
        );

        currentSession = currentSession.copyWith(
          results: reRanked,
          agentReport: agentReport,
        );
      } else {
        agentReport = agentReport.copyWith(
          isThinking: false,
          clearStatusMessage: true,
        );
        currentSession = currentSession.copyWith(agentReport: agentReport);
      }
    }

    totalWatch.stop();
    final finalSession = currentSession.copyWith(
      isComplete: true,
      totalLatencyMs: totalWatch.elapsedMilliseconds,
    );
    await historyDb.saveSession(finalSession);
    yield finalSession;
  }

  Stream<SearchSession> _runConcurrentFanOut({
    required List<SearchProvider> providers,
    required SearchRequest request,
    required Map<String, String> apiKeys,
    required Map<String, double> weights,
    required Map<String, ProviderRunStatus> statuses,
    required List<ProviderResult> accumulatedHits,
    required AgentReport? agentReport,
    required Stopwatch totalWatch,
    int timeoutSeconds = 8,
    required bool markCompleteWhenDone,
    CancelToken? cancelToken,
  }) {
    final controller = StreamController<SearchSession>();
    int completedCount = 0;
    const int maxConcurrent = 8;
    int nextIndex = 0;

    Future<void> launchNext() async {
      while (nextIndex < providers.length) {
        if (cancelToken?.isCancelled ?? false) break;
        final provider = providers[nextIndex++];
        final sw = Stopwatch()..start();
        final prevHitCount = statuses[provider.id]?.hitCount ?? 0;

        try {
          final hits = await provider
              .search(
                request,
                apiKey: apiKeys[provider.id],
                cancelToken: cancelToken,
              )
              .timeout(Duration(seconds: timeoutSeconds));
          sw.stop();

          accumulatedHits.addAll(hits);
          final totalProviderHits = prevHitCount + hits.length;
          statuses[provider.id] = ProviderRunStatus(
            providerId: provider.id,
            providerName: provider.name,
            state: totalProviderHits == 0
                ? EngineRunState.empty
                : EngineRunState.completed,
            hitCount: totalProviderHits,
            latencyMs: sw.elapsedMilliseconds,
            requiresKey: provider.requiresApiKey,
          );
        } on TimeoutException {
          sw.stop();
          statuses[provider.id] = ProviderRunStatus(
            providerId: provider.id,
            providerName: provider.name,
            state: prevHitCount > 0
                ? EngineRunState.completed
                : EngineRunState.timeout,
            hitCount: prevHitCount,
            latencyMs: sw.elapsedMilliseconds,
            errorMessage: 'Timed out after ${timeoutSeconds}s',
            requiresKey: provider.requiresApiKey,
          );
        } catch (err) {
          sw.stop();
          final mapped = DioClient.mapError(err);
          statuses[provider.id] = ProviderRunStatus(
            providerId: provider.id,
            providerName: provider.name,
            state: prevHitCount > 0
                ? EngineRunState.completed
                : (mapped.isTimeout
                    ? EngineRunState.timeout
                    : (mapped.isRateLimit
                        ? EngineRunState.rateLimited
                        : EngineRunState.error)),
            hitCount: prevHitCount,
            latencyMs: sw.elapsedMilliseconds,
            errorMessage: mapped.message,
            requiresKey: provider.requiresApiKey,
          );
        }

        completedCount++;
        final fusedNow = fusionEngine.fuseAndRank(
          rawHits: accumulatedHits,
          request: request,
          providerWeights: weights,
        );

        final isAllDone =
            markCompleteWhenDone && completedCount >= providers.length;
        final snapshot = SearchSession(
          id: request.id,
          request: request,
          results: fusedNow,
          providerStatuses: Map<String, ProviderRunStatus>.from(statuses),
          agentReport: agentReport,
          isComplete: isAllDone,
          totalLatencyMs: totalWatch.elapsedMilliseconds,
          createdAt: request.createdAt,
        );

        if (!controller.isClosed) {
          controller.add(snapshot);
        }
      }
    }

    final workerCount =
        providers.length < maxConcurrent ? providers.length : maxConcurrent;
    unawaited(
      Future.wait(List.generate(workerCount, (_) => launchNext())).whenComplete(
        () async {
          if (!controller.isClosed) {
            await controller.close();
          }
        },
      ),
    );

    return controller.stream;
  }
}
