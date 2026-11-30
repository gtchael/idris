import 'dart:async';

import 'package:dio/dio.dart';

import '../../core/network/dio_client.dart';
import '../../core/network/image_relay_service.dart';
import '../../core/storage/local_history_db.dart';
import '../../core/storage/secure_vault_service.dart';
import '../../domain/interfaces/search_provider.dart';
import '../../domain/models/provider_result.dart';
import '../../domain/models/provider_status.dart';
import '../../domain/models/search_modality.dart';
import '../../domain/models/search_request.dart';
import '../../domain/models/search_session.dart';
import '../preprocessors/description_planner_service.dart';
import '../preprocessors/text_preprocessor.dart';
import '../providers/provider_registry.dart';
import 'consensus_fusion_engine.dart';

/// Concurrent multimodal fan-out orchestrator with bounded parallelism,
/// per-provider 8s circuit-breaker timeouts, pHash SQLite cache lookup,
/// and progressive real-time `Stream<SearchSession>` emission.
class SearchOrchestrator {
  final ProviderRegistry registry;
  final ConsensusFusionEngine fusionEngine;
  final DescriptionPlannerService descriptionPlanner;
  final TextPreprocessor textPreprocessor;
  final ImageRelayService imageRelay;
  final SecureVaultService vault;
  final LocalHistoryDb historyDb;

  SearchOrchestrator({
    required this.registry,
    required this.fusionEngine,
    required this.descriptionPlanner,
    required this.textPreprocessor,
    required this.imageRelay,
    required this.vault,
    required this.historyDb,
  });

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
      if (cached != null && cached.results.isNotEmpty) {
        yield cached;
        return;
      }
    }

    var request = initialRequest;

    // Load vault keys & toggles
    final allIds = registry.allProviders.map((p) => p.id).toList();
    final apiKeys = await vault.getAllApiKeys(allIds);
    final enabledStates = await vault.getAllEnabledStates(allIds);
    final relayEnabled = await vault.isEphemeralRelayEnabled();
    final imgbbKey = await vault.getImgbbKey();

    // 2. Pre-search query deconstruction / OSINT enrichment
    if (request.modality == SearchModality.description &&
        request.artifact.searchPlan == null &&
        request.rawQuery.trim().isNotEmpty) {
      final plan = await descriptionPlanner.buildPlan(
        request.rawQuery,
        geminiApiKey: apiKeys['gemini_planner'],
        geminiEnabled: enabledStates['gemini_planner'] ?? true,
        cancelToken: cancelToken,
      );
      request = request.copyWith(
        artifact: request.artifact.copyWith(searchPlan: plan),
      );
    } else if (request.modality == SearchModality.exactText &&
        request.artifact.textOsint == null &&
        request.rawQuery.trim().isNotEmpty) {
      final osint = textPreprocessor.analyzeText(request.rawQuery);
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
            ((enabledStates['serpapi_yandex'] ?? true) &&
                (apiKeys['serpapi_yandex']?.isNotEmpty ?? false)));

    if (needsUrlRelay) {
      final uploadedUrl = await imageRelay.uploadEphemeralImage(
        imageBytes: request.effectiveImageBytes!,
        fileName: request.artifact.fileName ?? 'query.jpg',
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

    // Apply Fast Sweep cap (top 6 fastest active providers) vs Deep Dive (all active)
    List<SearchProvider> selectedProviders = runnableProviders;
    if (request.depth == SearchDepth.fastSweep &&
        runnableProviders.length > 6) {
      final fastEligible =
          runnableProviders.where((p) => p.supportsFastSweep).toList();
      selectedProviders = (fastEligible.length >= 6
              ? fastEligible
              : runnableProviders)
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
      isComplete: false,
      totalLatencyMs: totalWatch.elapsedMilliseconds,
      createdAt: request.createdAt,
    );
    yield currentSession;

    if (selectedProviders.isEmpty) {
      totalWatch.stop();
      final doneEmpty = currentSession.copyWith(
        isComplete: true,
        totalLatencyMs: totalWatch.elapsedMilliseconds,
      );
      yield doneEmpty;
      return;
    }

    // 5. Concurrent fan-out with progressive streaming fusion updates
    final accumulatedHits = <ProviderResult>[];
    final controller = StreamController<SearchSession>();
    int completedCount = 0;
    const int maxConcurrent = 8;
    int nextIndex = 0;

    Future<void> launchNext() async {
      while (nextIndex < selectedProviders.length) {
        if (cancelToken?.isCancelled ?? false) break;
        final provider = selectedProviders[nextIndex++];
        final sw = Stopwatch()..start();

        try {
          final hits = await provider
              .search(
                request,
                apiKey: apiKeys[provider.id],
                cancelToken: cancelToken,
              )
              .timeout(const Duration(seconds: 8));
          sw.stop();

          accumulatedHits.addAll(hits);
          statuses[provider.id] = ProviderRunStatus(
            providerId: provider.id,
            providerName: provider.name,
            state: hits.isEmpty
                ? EngineRunState.empty
                : EngineRunState.completed,
            hitCount: hits.length,
            latencyMs: sw.elapsedMilliseconds,
            requiresKey: provider.requiresApiKey,
          );
        } on TimeoutException {
          sw.stop();
          statuses[provider.id] = ProviderRunStatus(
            providerId: provider.id,
            providerName: provider.name,
            state: EngineRunState.timeout,
            latencyMs: sw.elapsedMilliseconds,
            errorMessage: 'Timed out after 8s',
            requiresKey: provider.requiresApiKey,
          );
        } catch (err) {
          sw.stop();
          final mapped = DioClient.mapError(err);
          statuses[provider.id] = ProviderRunStatus(
            providerId: provider.id,
            providerName: provider.name,
            state: mapped.isTimeout
                ? EngineRunState.timeout
                : (mapped.isRateLimit
                    ? EngineRunState.rateLimited
                    : EngineRunState.error),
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

        final isAllDone = completedCount >= selectedProviders.length;
        currentSession = SearchSession(
          id: request.id,
          request: request,
          results: fusedNow,
          providerStatuses: Map<String, ProviderRunStatus>.from(statuses),
          isComplete: isAllDone,
          totalLatencyMs: totalWatch.elapsedMilliseconds,
          createdAt: request.createdAt,
        );

        if (!controller.isClosed) {
          controller.add(currentSession);
        }
      }
    }

    final workerCount = selectedProviders.length < maxConcurrent
        ? selectedProviders.length
        : maxConcurrent;
    unawaited(
      Future.wait(List.generate(workerCount, (_) => launchNext())).whenComplete(
        () async {
          totalWatch.stop();
          if (!controller.isClosed) {
            await controller.close();
          }
        },
      ),
    );

    await for (final snapshot in controller.stream) {
      yield snapshot;
    }

    final finalSession = currentSession.copyWith(
      isComplete: true,
      totalLatencyMs: totalWatch.elapsedMilliseconds,
    );
    await historyDb.saveSession(finalSession);
    yield finalSession;
  }
}
