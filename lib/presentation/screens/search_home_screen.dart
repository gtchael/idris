import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../domain/models/search_modality.dart';
import '../state/search_controller.dart';
import '../widgets/consensus_hero_card.dart';
import '../widgets/keyframe_picker_modal.dart';
import '../widgets/live_engine_radar.dart';
import '../widgets/modality_pill_bar.dart';
import '../widgets/result_card.dart';
import '../widgets/universal_dropzone.dart';

class SearchHomeScreen extends ConsumerWidget {
  const SearchHomeScreen({super.key});

  static const List<(SearchModality, String, String)> _starterExamples = [
    (
      SearchModality.description,
      'Film Clue',
      'early 2010s sci-fi movie where a guy wakes up in a yellow room with a glowing cube',
    ),
    (
      SearchModality.description,
      'MIT Paper Clue',
      'MIT research paper PDF about transparent solar cells on windows',
    ),
    (
      SearchModality.description,
      'Music Video Clue',
      'synth-pop song whose music video has neon roller skaters at night',
    ),
    (
      SearchModality.exactText,
      'DOI Lookup',
      '10.1038/nature14539',
    ),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ws = ref.watch(searchControllerProvider);
    final ctrl = ref.read(searchControllerProvider.notifier);
    final theme = Theme.of(context);
    final session = ws.activeSession;

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 980),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 32),
          children: [
            // Workspace Title
            Text(
              'Deep-Dive Universal Reverse Search',
              style: theme.textTheme.headlineMedium,
            ),
            const SizedBox(height: 4),
            Text(
              'Describe anything from memory or drop an image, video, PDF, document, audio clip, or OSINT identifier. Zero accounts — 100% local vault.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 16),

            // 1. Modality Pill Switcher
            ModalityPillBar(
              selected: ws.modality,
              onSelected: ctrl.setModality,
            ),
            const SizedBox(height: 14),

            // 2. Unified Input & Dropzone Canvas
            UniversalDropzone(
              modality: ws.modality,
              query: ws.rawQuery,
              artifact: ws.artifact,
              isPreprocessing: ws.isPreprocessing,
              isRecordingAudio: ws.isRecordingAudio,
              onQueryChanged: ctrl.setRawQuery,
              onPickImage: (src) => ctrl.pickImage(source: src),
              onCropImage: () => ctrl.cropCurrentImage(context),
              onPickVideo: ctrl.pickVideo,
              onOpenKeyframeModal: () {
                showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => Consumer(
                    builder: (context, modalRef, _) {
                      final frames = modalRef
                          .watch(searchControllerProvider)
                          .artifact
                          .keyframes;
                      return KeyframePickerModal(
                        keyframes: frames,
                        onToggleFrame: ctrl.toggleKeyframeSelection,
                      );
                    },
                  ),
                );
              },
              onPickDocument: ctrl.pickDocument,
              onToggleMicRecord: ctrl.toggleMicRecording,
              onPickAudioFile: ctrl.pickAudioFile,
              onClearAttachment: ctrl.clearAttachment,
              onSubmitSearch: () async {
                final started = await ctrl.executeSearch();
                if (started && context.mounted) {
                  // Results stream right below AND in the Results tab
                }
              },
            ),

            if (ws.statusBanner != null) ...[
              const SizedBox(height: 10),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.warmAmber.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: AppColors.warmAmber.withValues(alpha: 0.4),
                  ),
                ),
                child: Text(
                  ws.statusBanner!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.warmAmber,
                  ),
                ),
              ),
            ],

            const SizedBox(height: 14),

            // 3. Search Depth Switch + Execute Button
            Wrap(
              spacing: 12,
              runSpacing: 10,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SegmentedButton<SearchDepth>(
                  segments: const [
                    ButtonSegment(
                      value: SearchDepth.fastSweep,
                      icon: Icon(Icons.bolt, size: 17),
                      label: Text('Fast Sweep'),
                    ),
                    ButtonSegment(
                      value: SearchDepth.deepDive,
                      icon: Icon(Icons.layers_outlined, size: 17),
                      label: Text('Deep Dive'),
                    ),
                  ],
                  selected: {ws.depth},
                  onSelectionChanged: (set) => ctrl.setDepth(set.first),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (ws.isSearching)
                      OutlinedButton.icon(
                        onPressed: ctrl.cancelActiveSearch,
                        icon: const Icon(Icons.stop, size: 16),
                        label: const Text('Stop'),
                      ),
                    if (ws.isSearching) const SizedBox(width: 8),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 13,
                        ),
                      ),
                      onPressed: ws.isPreprocessing
                          ? null
                          : () async {
                              await ctrl.executeSearch();
                            },
                      icon: ws.isSearching
                          ? const SizedBox(
                              width: 15,
                              height: 15,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.radar, size: 18),
                      label: Text(
                        ws.isSearching
                            ? 'Scanning Engines...'
                            : 'Run ${ws.depth.label}',
                      ),
                    ),
                  ],
                ),
              ],
            ),

            // Quick Detective Starter Chips when idle
            if (session == null && ws.rawQuery.isEmpty && !ws.artifact.hasAnyAttachment) ...[
              const SizedBox(height: 22),
              Text(
                'TRY A ZERO-KEY DETECTIVE QUERY',
                style: AppTypography.mono(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppColors.darkTextSecondary,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (mod, label, sample) in _starterExamples)
                    ActionChip(
                      avatar: const Icon(Icons.auto_fix_high, size: 15),
                      label: Text(label),
                      onPressed: () {
                        ctrl.setModality(mod);
                        ctrl.setRawQuery(sample);
                      },
                    ),
                ],
              ),
            ],

            // 4. Live Engine Radar + Progressive Results Stream
            if (session != null) ...[
              const SizedBox(height: 20),
              LiveEngineRadar(
                statuses: session.providerStatuses,
                isSearching: ws.isSearching,
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Streaming Consensus Hits (${session.results.length})',
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => context.go('/results'),
                    icon: const Icon(Icons.biotech_outlined, size: 17),
                    label: const Text('Full Inspector & Filters'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (session.results.isEmpty && !ws.isSearching)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      'No hits returned across active engines. Try broadening your description clues, enabling Deep Dive, or adding free API keys in the Provider Vault.',
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                )
              else if (session.results.isNotEmpty) ...[
                ConsensusHeroCard(
                  result: session.results.first,
                  activeEngineTotal: session.activeEngineCount,
                ),
                const SizedBox(height: 10),
                for (int i = 1; i < session.results.length && i < 6; i++) ...[
                  ResultCard(
                    result: session.results[i],
                    displayRank: i + 1,
                  ),
                  const SizedBox(height: 8),
                ],
                if (session.results.length > 6)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: OutlinedButton.icon(
                      onPressed: () => context.go('/results'),
                      icon: const Icon(Icons.arrow_forward, size: 16),
                      label: Text(
                        'View all ${session.results.length} ranked results & Web Handoff',
                      ),
                    ),
                  ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
