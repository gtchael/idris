import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/provider_catalog.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../state/vault_controller.dart';
import '../widgets/provider_config_tile.dart';

class ProviderVaultScreen extends ConsumerStatefulWidget {
  const ProviderVaultScreen({super.key});

  @override
  ConsumerState<ProviderVaultScreen> createState() =>
      _ProviderVaultScreenState();
}

class _ProviderVaultScreenState extends ConsumerState<ProviderVaultScreen> {
  String _searchFilter = '';
  final TextEditingController _imgbbController = TextEditingController();

  @override
  void dispose() {
    _imgbbController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vaultAsync = ref.watch(vaultControllerProvider);
    final vaultCtrl = ref.read(vaultControllerProvider.notifier);
    final theme = Theme.of(context);

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 980),
        child: vaultAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => Center(child: Text('Vault load error: $err')),
          data: (vState) {
            if (_imgbbController.text.isEmpty && vState.imgbbKey != null) {
              _imgbbController.text = vState.imgbbKey!;
            }

            final filteredEntries = ProviderCatalog.entries.where((e) {
              if (_searchFilter.trim().isEmpty) return true;
              final q = _searchFilter.toLowerCase();
              return e.name.toLowerCase().contains(q) ||
                  e.subtitle.toLowerCase().contains(q) ||
                  e.id.toLowerCase().contains(q);
            }).toList();

            final keylessGroup = filteredEntries
                .where((e) => e.group == ProviderTierGroup.keyless)
                .toList();
            final keyedGroup = filteredEntries
                .where((e) => e.group == ProviderTierGroup.freeTierKeyed)
                .toList();

            return ListView(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 40),
              children: [
                Text(
                  'Provider Vault (${vState.activeEngineCount}/${ProviderCatalog.entries.length} Active)',
                  style: theme.textTheme.headlineMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  'All keys are encrypted locally via Android Keystore / iOS Keychain (`flutter_secure_storage`). Zero servers, zero accounts.',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 16),

                // Ephemeral Image Relay Privacy & Configuration Card
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.cloud_sync_outlined,
                              color: AppColors.electricCobalt,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Ephemeral Image Relay (URL Reverse Search Bridge)',
                                    style: theme.textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    vState.ephemeralRelayEnabled
                                        ? 'ON · Uploads temporary 10–60m anonymous URLs (ImgBB / tmpfiles.org / litterbox / 0x0.st) ONLY when SerpApi Lens/Yandex or 1-Tap Web Handoff needs a public URL.'
                                        : 'STRICT LOCAL-ONLY MODE · Local photos are sent only as direct bytes (trace.moe, SauceNAO, Cloud Vision, Wikimedia SHA-1, ML Kit OCR) and never relayed to temporary URLs.',
                                    style: theme.textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            Switch(
                              value: vState.ephemeralRelayEnabled,
                              onChanged: vaultCtrl.toggleEphemeralRelay,
                            ),
                          ],
                        ),
                        if (vState.ephemeralRelayEnabled) ...[
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _imgbbController,
                                  obscureText: true,
                                  style: AppTypography.mono(fontSize: 12),
                                  decoration: const InputDecoration(
                                    isDense: true,
                                    hintText:
                                        'Optional free api.imgbb.com key (10-min auto-expiring relay)',
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              FilledButton.tonal(
                                onPressed: () {
                                  vaultCtrl.saveImgbbKey(_imgbbController.text);
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Saved optional ImgBB key'),
                                    ),
                                  );
                                },
                                child: const Text('Save'),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 14),

                // Search Bar
                TextField(
                  onChanged: (v) => setState(() => _searchFilter = v),
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search, size: 18),
                    hintText:
                        'Filter 29 engines by name, modality, or specialty...',
                  ),
                ),

                if (keylessGroup.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  Text(
                    ProviderTierGroup.keyless.title.toUpperCase(),
                    style: AppTypography.mono(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.signalEmerald,
                    ),
                  ),
                  const SizedBox(height: 10),
                  for (final entry in keylessGroup) ...[
                    ProviderConfigTile(
                      entry: entry,
                      currentKey: vState.apiKeys[entry.id],
                      isEnabled: vState.enabledStates[entry.id] ?? true,
                      isPinging: vState.pingingIds.contains(entry.id),
                      lastPing: vState.pingResults[entry.id],
                      onToggleEnabled: (val) =>
                          vaultCtrl.toggleProvider(entry.id, val),
                      onSaveKey: (key) => vaultCtrl.saveApiKey(entry.id, key),
                      onTestConnection: () =>
                          vaultCtrl.testProviderConnection(entry.id),
                    ),
                    const SizedBox(height: 10),
                  ],
                ],

                if (keyedGroup.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  Text(
                    ProviderTierGroup.freeTierKeyed.title.toUpperCase(),
                    style: AppTypography.mono(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.electricCobalt,
                    ),
                  ),
                  const SizedBox(height: 10),
                  for (final entry in keyedGroup) ...[
                    ProviderConfigTile(
                      entry: entry,
                      currentKey: vState.apiKeys[entry.id],
                      isEnabled: vState.enabledStates[entry.id] ?? true,
                      isPinging: vState.pingingIds.contains(entry.id),
                      lastPing: vState.pingResults[entry.id],
                      onToggleEnabled: (val) =>
                          vaultCtrl.toggleProvider(entry.id, val),
                      onSaveKey: (key) => vaultCtrl.saveApiKey(entry.id, key),
                      onTestConnection: () =>
                          vaultCtrl.testProviderConnection(entry.id),
                    ),
                    const SizedBox(height: 10),
                  ],
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}
