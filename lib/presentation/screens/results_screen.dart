import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../domain/models/search_modality.dart';
import '../../domain/models/search_session.dart';
import '../state/history_controller.dart';
import '../state/search_controller.dart';
import '../widgets/agent_verdict_card.dart';
import '../widgets/artifact_inspector_sheet.dart';
import '../widgets/consensus_hero_card.dart';
import '../widgets/live_engine_radar.dart';
import '../widgets/result_card.dart';

class ResultsScreen extends ConsumerWidget {
  const ResultsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ws = ref.watch(searchControllerProvider);
    final ctrl = ref.read(searchControllerProvider.notifier);
    final session = ws.activeSession;
    final theme = Theme.of(context);

    final bgColor = isDark ? const Color(0xFF0E0B1A) : AppColors.lightBackground;
    final textPrimary = isDark ? Colors.white : AppColors.deepIndigo;
    final textSecondary =
        isDark ? const Color(0xFFB8AEE0) : AppColors.lightTextSecondary;
    final cardColor = isDark ? const Color(0xFF1A1430) : Colors.white;
    final borderColor =
        isDark ? const Color(0xFF332859) : AppColors.lavenderBorder;
    final accentPurple =
        isDark ? const Color(0xFFA78BFA) : AppColors.royalPurple;

    if (session == null) {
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
          title: Text(
            'Live Results',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: textPrimary,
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
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.troubleshoot_outlined,
                    size: 52,
                    color: accentPurple,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'No Active Investigation Yet',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: textPrimary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Start a search in OmniSearch or reopen any saved session from your Local Vault.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: textSecondary),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.royalPurple,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () => context.go('/'),
                    icon: const Icon(Icons.manage_search, size: 18),
                    label: const Text('Go to OmniSearch'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final filtered = ws.filteredResults;
    final contributingEngines = <String, String>{};
    for (final r in session.results) {
      for (int i = 0; i < r.matchedByProviders.length; i++) {
        contributingEngines[r.matchedByProviders[i]] =
            r.matchedByProviderNames[i];
      }
    }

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
        title: Text(
          'Live Results (${session.results.length})',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: textPrimary,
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
            constraints: const BoxConstraints(maxWidth: 1020),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 36),
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          session.request.displaySummary,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: textPrimary,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${session.results.length} canonical hits · ${session.respondingEngineCount}/${session.activeEngineCount} engines · ${session.totalLatencyMs}ms',
                              style: AppTypography.mono(
                                fontSize: 11.5,
                                color: AppColors.signalEmerald,
                              ),
                            ),
                            if (session.fromCache) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.cyanInfo
                                      .withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  'pHash Cache Hit',
                                  style: AppTypography.mono(
                                    fontSize: 10.5,
                                    color: AppColors.cyanInfo,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (session.fromCache)
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              backgroundColor: cardColor,
                              foregroundColor: textPrimary,
                              side: BorderSide(color: borderColor),
                            ),
                            onPressed: () =>
                                ctrl.executeSearch(bypassCache: true),
                            icon: const Icon(Icons.refresh, size: 15),
                            label: const Text('Live Re-run'),
                          ),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            backgroundColor: cardColor,
                            foregroundColor: textPrimary,
                            side: BorderSide(color: borderColor),
                          ),
                          onPressed: () {
                            showModalBottomSheet<void>(
                              context: context,
                              isScrollControlled: true,
                              builder: (_) => ArtifactInspectorSheet(
                                request: session.request,
                              ),
                            );
                          },
                          icon: const Icon(Icons.biotech_outlined, size: 16),
                          label: const Text('Forensic Drawer'),
                        ),
                        _PinBoardButton(
                          session: session,
                          cardColor: cardColor,
                          borderColor: borderColor,
                          textPrimary: textPrimary,
                        ),
                        PopupMenuButton<String>(
                          tooltip: 'Export Dossier',
                          onSelected: (fmt) async {
                            final content = fmt == 'md'
                                ? session.toMarkdownReport()
                                : session.toPrettyJsonReport();
                            await SharePlus.instance.share(
                              ShareParams(
                                text: content,
                                subject:
                                    'Idris Report — ${session.request.displaySummary}',
                              ),
                            );
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                              value: 'md',
                              child: Text('Share Markdown Report (.md)'),
                            ),
                            PopupMenuItem(
                              value: 'json',
                              child: Text('Share JSON Evidence (.json)'),
                            ),
                          ],
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: cardColor,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: borderColor),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.ios_share,
                                  size: 15,
                                  color: textPrimary,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  'Export',
                                  style: TextStyle(color: textPrimary),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                if (session.agentReport != null) ...[
                  const SizedBox(height: 14),
                  AgentVerdictCard(
                    report: session.agentReport!,
                    onRunFollowUp: ctrl.runAgentFollowUp,
                  ),
                ],
                const SizedBox(height: 14),
                LiveEngineRadar(
                  statuses: session.providerStatuses,
                  isSearching: ws.isSearching,
                ),
                const SizedBox(height: 14),
                _WebHandoffBar(
                  session: session,
                  cardColor: cardColor,
                  borderColor: borderColor,
                  textSecondary: textSecondary,
                  onEnsureImageUrl: ctrl.ensureRelayedImageUrlForHandoff,
                ),
                const SizedBox(height: 16),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final tab in SmartResultTab.values)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(tab.label),
                            selected: ws.selectedTab == tab,
                            selectedColor: AppColors.royalPurple,
                            backgroundColor: cardColor,
                            labelStyle: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: ws.selectedTab == tab
                                  ? Colors.white
                                  : textPrimary,
                            ),
                            side: BorderSide(
                              color: ws.selectedTab == tab
                                  ? AppColors.royalPurple
                                  : borderColor,
                            ),
                            onSelected: (_) => ctrl.setResultTab(
                              tab,
                              engineId: contributingEngines.keys.firstOrNull,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (ws.selectedTab == SmartResultTab.byEngine &&
                    contributingEngines.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final entry in contributingEngines.entries)
                        FilterChip(
                          label: Text(entry.value),
                          selected: ws.selectedEngineId == entry.key,
                          selectedColor: AppColors.royalPurple,
                          backgroundColor: cardColor,
                          labelStyle: TextStyle(
                            color: ws.selectedEngineId == entry.key
                                ? Colors.white
                                : textPrimary,
                          ),
                          side: BorderSide(color: borderColor),
                          onSelected: (_) => ctrl.setResultTab(
                            SmartResultTab.byEngine,
                            engineId: entry.key,
                          ),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 14),
                if (filtered.isEmpty)
                  Card(
                    color: cardColor,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(color: borderColor),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(22),
                      child: Text(
                        ws.isSearching
                            ? 'Waiting for active search providers to stream matching results...'
                            : 'No results match the selected filter tab.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: textSecondary,
                        ),
                      ),
                    ),
                  )
                else ...[
                  if (ws.selectedTab == SmartResultTab.allRanked) ...[
                    ConsensusHeroCard(
                      result: filtered.first,
                      activeEngineTotal: session.activeEngineCount,
                    ),
                    const SizedBox(height: 12),
                    for (int i = 1; i < filtered.length; i++) ...[
                      ResultCard(result: filtered[i], displayRank: i + 1),
                      const SizedBox(height: 8),
                    ],
                  ] else
                    for (int i = 0; i < filtered.length; i++) ...[
                      ResultCard(result: filtered[i], displayRank: i + 1),
                      const SizedBox(height: 8),
                    ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PinBoardButton extends ConsumerWidget {
  final SearchSession session;
  final Color cardColor;
  final Color borderColor;
  final Color textPrimary;

  const _PinBoardButton({
    required this.session,
    required this.cardColor,
    required this.borderColor,
    required this.textPrimary,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final historyState = ref.watch(historyControllerProvider).value;
    final boards = historyState?.collections ??
        const ['Case Files', 'Verified Sources', 'Reading Queue'];

    return PopupMenuButton<String>(
      tooltip: 'Pin to Evidence Collection',
      onSelected: (val) async {
        final target = val == '__unpin__' ? null : val;
        await ref
            .read(historyControllerProvider.notifier)
            .pinSession(session.id, target);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                target == null
                    ? 'Removed from Evidence Board'
                    : 'Pinned to "$target"',
              ),
            ),
          );
        }
      },
      itemBuilder: (_) => [
        for (final b in boards)
          PopupMenuItem(
            value: b,
            child: Text('Pin to $b'),
          ),
        if (session.pinnedCollection != null)
          const PopupMenuItem(
            value: '__unpin__',
            child: Text('Unpin from Board'),
          ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: borderColor),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              session.pinnedCollection != null
                  ? Icons.bookmark
                  : Icons.bookmark_border,
              size: 16,
              color: session.pinnedCollection != null
                  ? AppColors.signalEmerald
                  : textPrimary,
            ),
            const SizedBox(width: 6),
            Text(
              session.pinnedCollection ?? 'Pin',
              style: TextStyle(color: textPrimary),
            ),
          ],
        ),
      ),
    );
  }
}

class _WebHandoffBar extends StatelessWidget {
  final SearchSession session;
  final Color cardColor;
  final Color borderColor;
  final Color textSecondary;
  final Future<String?> Function() onEnsureImageUrl;

  const _WebHandoffBar({
    required this.session,
    required this.cardColor,
    required this.borderColor,
    required this.textSecondary,
    required this.onEnsureImageUrl,
  });

  @override
  Widget build(BuildContext context) {
    final isVisual = session.request.modality == SearchModality.image ||
        session.request.modality == SearchModality.video;
    final q = Uri.encodeQueryComponent(session.request.primaryQuery);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            '1-TAP WEB HANDOFF:',
            style: AppTypography.mono(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: textSecondary,
            ),
          ),
          if (isVisual) ...[
            _HandoffButton(
              label: 'Google Lens Web',
              onTap: () => _launchVisualHandoff(
                context,
                (imgUrl) =>
                    'https://lens.google.com/uploadbyurl?url=${Uri.encodeQueryComponent(imgUrl)}',
                fallbackUrl: 'https://images.google.com/',
              ),
            ),
            _HandoffButton(
              label: 'Yandex Visual Web',
              onTap: () => _launchVisualHandoff(
                context,
                (imgUrl) =>
                    'https://yandex.com/images/search?rpt=imageview&url=${Uri.encodeQueryComponent(imgUrl)}',
                fallbackUrl: 'https://yandex.com/images/',
              ),
            ),
            _HandoffButton(
              label: 'TinEye Web',
              onTap: () => _launchVisualHandoff(
                context,
                (imgUrl) =>
                    'https://tineye.com/search?url=${Uri.encodeQueryComponent(imgUrl)}',
                fallbackUrl: 'https://tineye.com/',
              ),
            ),
            _HandoffButton(
              label: 'Bing Visual',
              onTap: () => _launchVisualHandoff(
                context,
                (imgUrl) =>
                    'https://www.bing.com/images/search?view=detailv2&iss=sbi&q=imgurl:${Uri.encodeQueryComponent(imgUrl)}',
                fallbackUrl: 'https://www.bing.com/visualsearch',
              ),
            ),
          ] else ...[
            _HandoffButton(
              label: 'Google Web',
              onTap: () => _launchSimple('https://www.google.com/search?q=$q'),
            ),
            _HandoffButton(
              label: 'Google Scholar',
              onTap: () =>
                  _launchSimple('https://scholar.google.com/scholar?q=$q'),
            ),
            _HandoffButton(
              label: 'Yandex Web',
              onTap: () =>
                  _launchSimple('https://yandex.com/search/?text=$q'),
            ),
            _HandoffButton(
              label: 'Wayback Web',
              onTap: () => _launchSimple(
                'https://web.archive.org/web/*/${session.request.rawQuery.trim()}',
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _launchVisualHandoff(
    BuildContext context,
    String Function(String imageUrl) urlBuilder, {
    required String fallbackUrl,
  }) async {
    final imgUrl = await onEnsureImageUrl();
    final target = (imgUrl != null && imgUrl.isNotEmpty)
        ? urlBuilder(imgUrl)
        : fallbackUrl;
    if (imgUrl == null && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Opening visual search home (enable Ephemeral Image Relay in Provider Vault for 1-tap auto-fill).',
          ),
        ),
      );
    }
    await _launchSimple(target);
  }

  Future<void> _launchSimple(String url) async {
    final uri = Uri.tryParse(url);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }
}

class _HandoffButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _HandoffButton({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return ActionChip(
      visualDensity: VisualDensity.compact,
      avatar: const Icon(Icons.launch, size: 13),
      label: Text(label),
      onPressed: onTap,
    );
  }
}