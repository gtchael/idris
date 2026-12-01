import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/provider_catalog.dart';
import '../../core/network/dio_client.dart';
import '../../core/network/image_relay_service.dart';
import '../../core/storage/local_history_db.dart';
import '../../core/storage/secure_vault_service.dart';
import '../../data/engine/consensus_fusion_engine.dart';
import '../../data/engine/search_agent_engine.dart';
import '../../data/engine/search_orchestrator.dart';
import '../../data/preprocessors/audio_preprocessor.dart';
import '../../data/preprocessors/description_planner_service.dart';
import '../../data/preprocessors/document_preprocessor.dart';
import '../../data/preprocessors/image_preprocessor.dart';
import '../../data/preprocessors/text_preprocessor.dart';
import '../../data/preprocessors/video_preprocessor.dart';
import '../../data/providers/provider_registry.dart';
import '../../domain/models/provider_status.dart';

// Core Singleton Providers
final dioClientProvider = Provider<DioClient>((ref) => DioClient());

final secureVaultServiceProvider = Provider<SecureVaultService>(
  (ref) => SecureVaultService(),
);

final localHistoryDbProvider = Provider<LocalHistoryDb>(
  (ref) => LocalHistoryDb(),
);

final imageRelayServiceProvider = Provider<ImageRelayService>(
  (ref) => ImageRelayService(ref.watch(dioClientProvider)),
);

final providerRegistryProvider = Provider<ProviderRegistry>(
  (ref) => ProviderRegistry(ref.watch(dioClientProvider)),
);

final imagePreprocessorProvider = Provider<ImagePreprocessor>(
  (ref) => ImagePreprocessor(),
);

final videoPreprocessorProvider = Provider<VideoPreprocessor>(
  (ref) => VideoPreprocessor(ref.watch(imagePreprocessorProvider)),
);

final documentPreprocessorProvider = Provider<DocumentPreprocessor>(
  (ref) => DocumentPreprocessor(),
);

final audioPreprocessorProvider = Provider<AudioPreprocessor>((ref) {
  final proc = AudioPreprocessor();
  ref.onDispose(proc.dispose);
  return proc;
});

final textPreprocessorProvider = Provider<TextPreprocessor>(
  (ref) => TextPreprocessor(),
);

final descriptionPlannerProvider = Provider<DescriptionPlannerService>(
  (ref) => DescriptionPlannerService(
    ref.watch(providerRegistryProvider).geminiPlanner,
  ),
);

final consensusFusionEngineProvider = Provider<ConsensusFusionEngine>(
  (ref) => ConsensusFusionEngine(),
);

final searchAgentEngineProvider = Provider<SearchAgentEngine>(
  (ref) => SearchAgentEngine(
    ref.watch(providerRegistryProvider).geminiPlanner,
  ),
);

final searchOrchestratorProvider = Provider<SearchOrchestrator>(
  (ref) => SearchOrchestrator(
    registry: ref.watch(providerRegistryProvider),
    fusionEngine: ref.watch(consensusFusionEngineProvider),
    descriptionPlanner: ref.watch(descriptionPlannerProvider),
    agentEngine: ref.watch(searchAgentEngineProvider),
    textPreprocessor: ref.watch(textPreprocessorProvider),
    imageRelay: ref.watch(imageRelayServiceProvider),
    vault: ref.watch(secureVaultServiceProvider),
    historyDb: ref.watch(localHistoryDbProvider),
  ),
);

// Theme Mode Controller
class ThemeModeNotifier extends Notifier<ThemeMode> {
  @override
  ThemeMode build() {
    _loadSaved();
    return ThemeMode.dark;
  }

  Future<void> _loadSaved() async {
    final saved = await ref.read(secureVaultServiceProvider).getThemeMode();
    state = saved;
  }

  Future<void> toggleTheme() async {
    final next = state == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    state = next;
    await ref.read(secureVaultServiceProvider).setThemeMode(next);
  }
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);

// Provider Vault State & Controller
class VaultState {
  final Map<String, String> apiKeys;
  final Map<String, bool> enabledStates;
  final Map<String, ProviderPingResult> pingResults;
  final Set<String> pingingIds;
  final bool ephemeralRelayEnabled;
  final String? imgbbKey;

  const VaultState({
    this.apiKeys = const {},
    this.enabledStates = const {},
    this.pingResults = const {},
    this.pingingIds = const {},
    this.ephemeralRelayEnabled = true,
    this.imgbbKey,
  });

  int get activeEngineCount {
    int count = 0;
    for (final entry in ProviderCatalog.entries) {
      final enabled = enabledStates[entry.id] ?? true;
      if (!enabled) continue;
      if (!entry.requiresKey || (apiKeys[entry.id]?.isNotEmpty ?? false)) {
        count++;
      }
    }
    return count;
  }

  VaultState copyWith({
    Map<String, String>? apiKeys,
    Map<String, bool>? enabledStates,
    Map<String, ProviderPingResult>? pingResults,
    Set<String>? pingingIds,
    bool? ephemeralRelayEnabled,
    String? imgbbKey,
    bool clearImgbbKey = false,
  }) {
    return VaultState(
      apiKeys: apiKeys ?? this.apiKeys,
      enabledStates: enabledStates ?? this.enabledStates,
      pingResults: pingResults ?? this.pingResults,
      pingingIds: pingingIds ?? this.pingingIds,
      ephemeralRelayEnabled:
          ephemeralRelayEnabled ?? this.ephemeralRelayEnabled,
      imgbbKey: clearImgbbKey ? null : (imgbbKey ?? this.imgbbKey),
    );
  }
}

class VaultController extends AsyncNotifier<VaultState> {
  @override
  Future<VaultState> build() async {
    final vault = ref.watch(secureVaultServiceProvider);
    final ids = ProviderCatalog.entries.map((e) => e.id).toList();
    final keys = await vault.getAllApiKeys(ids);
    final enabled = await vault.getAllEnabledStates(ids);
    final relay = await vault.isEphemeralRelayEnabled();
    final imgbb = await vault.getImgbbKey();

    return VaultState(
      apiKeys: keys,
      enabledStates: enabled,
      ephemeralRelayEnabled: relay,
      imgbbKey: imgbb,
    );
  }

  Future<void> saveApiKey(String providerId, String rawValue) async {
    final vault = ref.read(secureVaultServiceProvider);
    final clean = rawValue.trim();
    await vault.setApiKey(providerId, clean);
    // Keep SerpApi Lens & Yandex synchronized when user updates either
    if (providerId == 'serpapi_lens') {
      await vault.setApiKey('serpapi_yandex', clean);
    } else if (providerId == 'serpapi_yandex') {
      await vault.setApiKey('serpapi_lens', clean);
    }

    final current = state.value ?? const VaultState();
    final nextKeys = Map<String, String>.from(current.apiKeys);
    if (clean.isEmpty) {
      nextKeys.remove(providerId);
      if (providerId == 'serpapi_lens') nextKeys.remove('serpapi_yandex');
      if (providerId == 'serpapi_yandex') nextKeys.remove('serpapi_lens');
    } else {
      nextKeys[providerId] = clean;
      if (providerId == 'serpapi_lens') nextKeys['serpapi_yandex'] = clean;
      if (providerId == 'serpapi_yandex') nextKeys['serpapi_lens'] = clean;
    }
    state = AsyncData(current.copyWith(apiKeys: nextKeys));
  }

  Future<void> toggleProvider(String providerId, bool enabled) async {
    final vault = ref.read(secureVaultServiceProvider);
    await vault.setProviderEnabled(providerId, enabled);
    final current = state.value ?? const VaultState();
    final nextEnabled = Map<String, bool>.from(current.enabledStates)
      ..[providerId] = enabled;
    state = AsyncData(current.copyWith(enabledStates: nextEnabled));
  }

  Future<void> toggleEphemeralRelay(bool enabled) async {
    final vault = ref.read(secureVaultServiceProvider);
    await vault.setEphemeralRelayEnabled(enabled);
    final current = state.value ?? const VaultState();
    state = AsyncData(current.copyWith(ephemeralRelayEnabled: enabled));
  }

  Future<void> saveImgbbKey(String rawKey) async {
    final vault = ref.read(secureVaultServiceProvider);
    final clean = rawKey.trim();
    await vault.setImgbbKey(clean);
    final current = state.value ?? const VaultState();
    state = AsyncData(
      current.copyWith(
        imgbbKey: clean.isEmpty ? null : clean,
        clearImgbbKey: clean.isEmpty,
      ),
    );
  }

  Future<ProviderPingResult> testProviderConnection(String providerId) async {
    final registry = ref.read(providerRegistryProvider);
    final provider = registry.byId(providerId);
    if (provider == null) {
      return const ProviderPingResult(
        success: false,
        latencyMs: 0,
        message: 'Provider not found',
      );
    }

    final current = state.value ?? const VaultState();
    state = AsyncData(
      current.copyWith(pingingIds: {...current.pingingIds, providerId}),
    );

    final key = current.apiKeys[providerId];
    final ping = await provider.testConnection(apiKey: key);

    final updated = state.value ?? current;
    final nextPinging = Set<String>.from(updated.pingingIds)..remove(providerId);
    final nextResults = Map<String, ProviderPingResult>.from(updated.pingResults)
      ..[providerId] = ping;

    state = AsyncData(
      updated.copyWith(
        pingingIds: nextPinging,
        pingResults: nextResults,
      ),
    );
    return ping;
  }
}

final vaultControllerProvider =
    AsyncNotifierProvider<VaultController, VaultState>(VaultController.new);
