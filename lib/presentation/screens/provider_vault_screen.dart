import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final vaultAsync = ref.watch(vaultControllerProvider);
    final vaultCtrl = ref.read(vaultControllerProvider.notifier);
    final theme = Theme.of(context);

    final bgColor = isDark ? const Color(0xFF0E0B1A) : AppColors.lightBackground;
    final textPrimary = isDark ? Colors.white : AppColors.deepIndigo;
    final textSecondary =
        isDark ? const Color(0xFFB8AEE0) : AppColors.lightTextSecondary;
    final textMuted =
        isDark ? const Color(0xFF8C7FB8) : AppColors.lightTextMuted;
    final cardColor = isDark ? const Color(0xFF1A1430) : Colors.white;
    final inputBg = isDark ? const Color(0xFF251D42) : AppColors.softLavender;
    final accentPurple =
        isDark ? const Color(0xFFA78BFA) : AppColors.royalPurple;

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: bgColor,
        elevation: 0,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            color: textPrimary,
            size: 20,
          ),
          onPressed: () => context.canPop() ? context.pop() : context.go('/'),
        ),
        title: vaultAsync.maybeWhen(
          data: (vState) => Text(
            'Provider Vault (${vState.activeEngineCount}/${ProviderCatalog.entries.length} Active)',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: textPrimary,
            ),
          ),
          orElse: () => Text(
            'Provider Vault',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: textPrimary,
            ),
          ),
        ),
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: isDark
                ? const [
                    Color(0xFF0E0B1A),
                    Color(0xFF16102B),
                    Color(0xFF1F163D),
                  ]
                : const [
                    AppColors.lightBackground,
                    Color(0xFFEDE7FF),
                    Color(0xFFD5C5FF),
                  ],
          ),
        ),
        child: Align(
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
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 40),
                  children: [
                    Text(
                      'All keys are encrypted locally via Android Keystore / iOS Keychain (`flutter_secure_storage`). Zero servers, zero accounts.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: textSecondary,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Card(
                      color: cardColor,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.cloud_sync_outlined,
                                  color: accentPurple,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Ephemeral Image Relay (URL Reverse Search Bridge)',
                                        style:
                                            theme.textTheme.titleMedium?.copyWith(
                                          fontWeight: FontWeight.w700,
                                          color: textPrimary,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        vState.ephemeralRelayEnabled
                                            ? 'ON · Uploads temporary 10–60m anonymous URLs (ImgBB / tmpfiles.org / litterbox / 0x0.st) ONLY when SerpApi Lens/Yandex or 1-Tap Web Handoff needs a public URL.'
                                            : 'STRICT LOCAL-ONLY MODE · Local photos are sent only as direct bytes (trace.moe, Cloud Vision, Wikimedia SHA-1, ML Kit OCR) and never relayed to temporary URLs.',
                                        style:
                                            theme.textTheme.bodySmall?.copyWith(
                                          color: textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Switch(
                                  value: vState.ephemeralRelayEnabled,
                                  activeColor: AppColors.royalPurple,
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
                                      style: AppTypography.mono(
                                        fontSize: 12,
                                        color: textPrimary,
                                      ),
                                      decoration: InputDecoration(
                                        isDense: true,
                                        filled: true,
                                        fillColor: inputBg,
                                        hintText:
                                            'Optional free api.imgbb.com key (10-min auto-expiring relay)',
                                        hintStyle: TextStyle(
                                          color: textMuted,
                                          fontSize: 11.5,
                                        ),
                                        border: OutlineInputBorder(
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          borderSide: BorderSide.none,
                                        ),
                                        enabledBorder: OutlineInputBorder(
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          borderSide: BorderSide.none,
                                        ),
                                        focusedBorder: OutlineInputBorder(
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          borderSide: BorderSide.none,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  FilledButton(
                                    style: FilledButton.styleFrom(
                                      backgroundColor: AppColors.royalPurple,
                                      foregroundColor: Colors.white,
                                    ),
                                    onPressed: () {
                                      vaultCtrl
                                          .saveImgbbKey(_imgbbController.text);
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        const SnackBar(
                                          content:
                                              Text('Saved optional ImgBB key'),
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
                    TextField(
                      onChanged: (v) => setState(() => _searchFilter = v),
                      style: TextStyle(color: textPrimary),
                      decoration: InputDecoration(
                        prefixIcon: Icon(
                          Icons.search,
                          size: 18,
                          color: accentPurple,
                        ),
                        hintText:
                            'Filter ${ProviderCatalog.entries.length} engines by name, modality, or specialty...',
                        hintStyle: TextStyle(color: textMuted),
                        filled: true,
                        fillColor: cardColor,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide.none,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide.none,
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide.none,
                        ),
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
                          onSaveKey: (key) =>
                              vaultCtrl.saveApiKey(entry.id, key),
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
                          color: accentPurple,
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
                          onSaveKey: (key) =>
                              vaultCtrl.saveApiKey(entry.id, key),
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
        ),
      ),
    );
  }
}