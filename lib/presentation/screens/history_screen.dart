import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../state/history_controller.dart';
import '../state/search_controller.dart';

class HistoryScreen extends ConsumerWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final historyAsync = ref.watch(historyControllerProvider);
    final historyCtrl = ref.read(historyControllerProvider.notifier);
    final searchCtrl = ref.read(searchControllerProvider.notifier);
    final theme = Theme.of(context);

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 980),
        child: historyAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => Center(child: Text('Vault error: $err')),
          data: (hState) {
            final sessions = hState.filteredSessions;

            return ListView(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 36),
              children: [
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Local Vault & Evidence Boards',
                          style: theme.textTheme.headlineMedium,
                        ),
                        Text(
                          'Stored 100% offline in on-device SQLite (`idris_local_vault.db`).',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () =>
                              _showCreateBoardDialog(context, historyCtrl),
                          icon: const Icon(Icons.create_new_folder_outlined, size: 16),
                          label: const Text('New Board'),
                        ),
                        const SizedBox(width: 8),
                        if (hState.sessions.isNotEmpty)
                          TextButton.icon(
                            onPressed: () =>
                                historyCtrl.clearHistory(keepPinned: true),
                            icon: const Icon(Icons.cleaning_services_outlined, size: 16),
                            label: const Text('Clear Unpinned'),
                          ),
                      ],
                    ),
                  ],
                ),

                const SizedBox(height: 14),

                // Evidence Board Filter Chips
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text('All (${hState.sessions.length})'),
                          selected: hState.selectedCollection == null,
                          onSelected: (_) =>
                              historyCtrl.setCollectionFilter(null),
                        ),
                      ),
                      for (final board in hState.collections)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(board),
                            selected: hState.selectedCollection == board,
                            onSelected: (_) =>
                                historyCtrl.setCollectionFilter(board),
                          ),
                        ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                if (sessions.isEmpty)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Column(
                        children: [
                          const Icon(
                            Icons.inventory_2_outlined,
                            size: 40,
                            color: AppColors.darkTextMuted,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            hState.selectedCollection == null
                                ? 'Your local search history is empty.'
                                : 'No investigations pinned to "${hState.selectedCollection}" yet.',
                            style: theme.textTheme.bodyMedium,
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  for (final s in sessions) ...[
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.electricCobalt
                                        .withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                  child: Text(
                                    s.request.modality.pillLabel,
                                    style: AppTypography.mono(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.electricCobalt,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                if (s.pinnedCollection != null)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.signalEmerald
                                          .withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(5),
                                    ),
                                    child: Text(
                                      '★ ${s.pinnedCollection}',
                                      style: AppTypography.mono(
                                        fontSize: 11,
                                        color: AppColors.signalEmerald,
                                      ),
                                    ),
                                  ),
                                const Spacer(),
                                Text(
                                  DateFormat('MMM d, HH:mm')
                                      .format(s.createdAt),
                                  style: AppTypography.mono(fontSize: 11),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              s.request.displaySummary,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${s.results.length} hits · Top confidence: ${s.results.isNotEmpty ? '${s.results.first.confidenceScore.toStringAsFixed(0)}%' : '—'} · ${s.totalLatencyMs}ms',
                              style: AppTypography.mono(
                                fontSize: 11.5,
                                color: AppColors.darkTextSecondary,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                FilledButton.tonalIcon(
                                  style: FilledButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                  ),
                                  onPressed: () {
                                    searchCtrl.loadSession(s);
                                    context.go('/results');
                                  },
                                  icon: const Icon(Icons.visibility_outlined, size: 15),
                                  label: const Text('Inspect'),
                                ),
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                  ),
                                  onPressed: () async {
                                    searchCtrl.loadSession(s);
                                    await searchCtrl.executeSearch(
                                      bypassCache: true,
                                    );
                                    if (context.mounted) {
                                      context.go('/results');
                                    }
                                  },
                                  icon: const Icon(Icons.replay, size: 15),
                                  label: const Text('Re-run'),
                                ),
                                TextButton.icon(
                                  style: TextButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                  ),
                                  onPressed: () async {
                                    await SharePlus.instance.share(
                                      ShareParams(
                                        text: s.toMarkdownReport(),
                                        subject:
                                            'Idris Report — ${s.request.displaySummary}',
                                      ),
                                    );
                                  },
                                  icon: const Icon(Icons.ios_share, size: 15),
                                  label: const Text('Export MD'),
                                ),
                                IconButton(
                                  tooltip: 'Delete entry',
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () =>
                                      historyCtrl.deleteSession(s.id),
                                  icon: const Icon(
                                    Icons.delete_outline,
                                    size: 18,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
              ],
            );
          },
        ),
      ),
    );
  }

  Future<void> _showCreateBoardDialog(
    BuildContext context,
    HistoryController ctrl,
  ) async {
    final textCtrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Create Evidence Board'),
        content: TextField(
          controller: textCtrl,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'e.g. Lost Sci-Fi Films, PhD Citations...',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              ctrl.createCollection(textCtrl.text);
              Navigator.of(ctx).pop();
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
    textCtrl.dispose();
  }
}
