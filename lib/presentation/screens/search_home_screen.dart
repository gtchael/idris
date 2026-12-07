import 'package:flutter/material.dart' hide SearchController;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/constants/provider_catalog.dart';
import '../../core/theme/app_colors.dart';
import '../../domain/models/search_modality.dart';
import '../state/history_controller.dart';
import '../state/search_controller.dart';
import '../state/vault_controller.dart';
import '../widgets/agent_verdict_card.dart';
import '../widgets/consensus_hero_card.dart';
import '../widgets/keyframe_picker_modal.dart';
import '../widgets/live_engine_radar.dart';
import '../widgets/result_card.dart';

class SearchHomeScreen extends ConsumerStatefulWidget {
  const SearchHomeScreen({super.key});

  @override
  ConsumerState<SearchHomeScreen> createState() => _SearchHomeScreenState();
}

class _SearchHomeScreenState extends ConsumerState<SearchHomeScreen> {
  late final TextEditingController _textController;
  final FocusNode _queryFocusNode = FocusNode();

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
  void initState() {
    super.initState();
    _textController = TextEditingController();
  }

  @override
  void dispose() {
    _textController.dispose();
    _queryFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ws = ref.watch(searchControllerProvider);
    final ctrl = ref.read(searchControllerProvider.notifier);
    final historyAsync = ref.watch(historyControllerProvider);
    final vaultAsync = ref.watch(vaultControllerProvider);
    final totalEngines = ProviderCatalog.entries.length;
    final activeEngines = vaultAsync.value?.activeEngineCount ?? totalEngines;
    final relayOn = vaultAsync.value?.ephemeralRelayEnabled ?? false;
    final session = ws.activeSession;

    final textPrimary = isDark ? Colors.white : AppColors.deepIndigo;
    final textSecondary =
        isDark ? const Color(0xFFB8AEE0) : AppColors.lightTextSecondary;
    final textMuted =
        isDark ? const Color(0xFF8C7FB8) : AppColors.lightTextMuted;
    final cardColor = isDark ? const Color(0xFF1A1430) : Colors.white;
    final chipBg = isDark ? const Color(0xFF251D42) : AppColors.softLavender;
    final borderColor =
        isDark ? const Color(0xFF332859) : AppColors.lavenderBorder;
    final accentPurple =
        isDark ? const Color(0xFFA78BFA) : AppColors.royalPurple;

    if (_textController.text != ws.rawQuery) {
      _textController.text = ws.rawQuery;
      _textController.selection =
          TextSelection.collapsed(offset: _textController.text.length);
    }

    return Container(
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
      child: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 110),
          children: [
            Row(
              children: [
                IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  icon: Icon(Icons.notes_rounded, color: textPrimary, size: 26),
                  onPressed: () => Scaffold.of(context).openDrawer(),
                ),
                const SizedBox(width: 10),
                Image.asset(
                  'assets.image/idris_logo.png',
                  width: 26,
                  height: 26,
                  errorBuilder: (_, __, ___) => Icon(
                    Icons.travel_explore_rounded,
                    color: accentPurple,
                    size: 26,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  'IDRIS',
                  style: TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1,
                    color: accentPurple,
                  ),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: () => context.push('/providers'),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                    decoration: BoxDecoration(
                      color: chipBg,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '$activeEngines engines',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: accentPurple,
                      ),
                    ),
                  ),
                ),
                const Spacer(),
                GestureDetector(
                  onTap: () => context.go('/settings'),
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color:
                          isDark ? AppColors.royalPurple : AppColors.deepIndigo,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.person_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: SearchModality.values.map((mod) {
                  final active = ws.modality == mod;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: GestureDetector(
                      onTap: () => ctrl.setModality(mod),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 13,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: active ? AppColors.royalPurple : cardColor,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _modalityIcon(mod),
                              size: 15,
                              color: active ? Colors.white : accentPurple,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              mod.pillLabel,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: active ? Colors.white : textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 10),
            Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.topCenter,
              children: [
                Container(
                  margin: const EdgeInsets.only(top: 120),
                  padding: const EdgeInsets.fromLTRB(14, 18, 14, 14),
                  decoration: BoxDecoration(
                    color: cardColor,
                    borderRadius: BorderRadius.circular(22),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.royalPurple
                            .withValues(alpha: isDark ? 0.25 : 0.12),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextField(
                        controller: _textController,
                        focusNode: _queryFocusNode,
                        onChanged: ctrl.setRawQuery,
                        minLines: 2,
                        maxLines: 4,
                        style: TextStyle(fontSize: 13, color: textPrimary),
                        decoration: InputDecoration(
                          hintText:
                              'Describe anything from memory (e.g., "early 2010s sci-fi movie where a guy wakes up in a yellow room with a glowing cube", "MIT PDF about algae solar windows", "synth-pop video with neon roller skaters")...',
                          hintStyle: TextStyle(
                            fontSize: 12,
                            height: 1.35,
                            color: textMuted,
                          ),
                          filled: false,
                          fillColor: Colors.transparent,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: EdgeInsets.zero,
                          isDense: true,
                        ),
                      ),
                      if (ws.isPreprocessing) ...[
                        const SizedBox(height: 10),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: const LinearProgressIndicator(minHeight: 3),
                        ),
                      ],
                      if (ws.artifact.hasAnyAttachment) ...[
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: chipBg,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (ws.artifact.primaryBytes != null) ...[
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(6),
                                  child: Image.memory(
                                    ws.artifact.primaryBytes!,
                                    width: 26,
                                    height: 26,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) => Icon(
                                      Icons.attachment_rounded,
                                      size: 15,
                                      color: accentPurple,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 7),
                              ] else ...[
                                Icon(
                                  Icons.attachment_rounded,
                                  size: 15,
                                  color: accentPurple,
                                ),
                                const SizedBox(width: 6),
                              ],
                              Flexible(
                                child: Text(
                                  ws.artifact.keyframes.isNotEmpty
                                      ? '${ws.modality.pillLabel} Attached (${ws.artifact.keyframes.length} ${ws.artifact.keyframes.length == 1 ? 'frame' : 'frames'})'
                                      : '${ws.modality.pillLabel} Attached',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: textPrimary,
                                  ),
                                ),
                              ),
                              if (ws.artifact.keyframes.isNotEmpty) ...[
                                const SizedBox(width: 8),
                                GestureDetector(
                                  onTap: () {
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
                                            onToggleFrame:
                                                ctrl.toggleKeyframeSelection,
                                          );
                                        },
                                      ),
                                    );
                                  },
                                  child: Text(
                                    'Frames',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: accentPurple,
                                    ),
                                  ),
                                ),
                              ],
                              const SizedBox(width: 8),
                              GestureDetector(
                                onTap: ctrl.clearAttachment,
                                child: Icon(
                                  Icons.close_rounded,
                                  size: 16,
                                  color: accentPurple,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Divider(height: 1, color: borderColor),
                      ),
                      Wrap(
                        spacing: 7,
                        runSpacing: 7,
                        children: [
                          _mediaChip(
                            icon: Icons.image_outlined,
                            label: 'Gallery',
                            chipBg: chipBg,
                            borderColor: borderColor,
                            textPrimary: textPrimary,
                            accentPurple: accentPurple,
                            onTap: () {
                              ctrl.setModality(SearchModality.image);
                              ctrl.pickImage(source: ImageSource.gallery);
                            },
                          ),
                          _mediaChip(
                            icon: Icons.movie_creation_outlined,
                            label: 'Video',
                            chipBg: chipBg,
                            borderColor: borderColor,
                            textPrimary: textPrimary,
                            accentPurple: accentPurple,
                            onTap: () {
                              ctrl.setModality(SearchModality.video);
                              ctrl.pickVideo();
                            },
                          ),
                          _mediaChip(
                            icon: Icons.description_outlined,
                            label: 'PDF / Doc',
                            chipBg: chipBg,
                            borderColor: borderColor,
                            textPrimary: textPrimary,
                            accentPurple: accentPurple,
                            onTap: () {
                              ctrl.setModality(SearchModality.pdf);
                              ctrl.pickDocument();
                            },
                          ),
                          _mediaChip(
                            icon: ws.isRecordingAudio
                                ? Icons.stop_circle_outlined
                                : Icons.mic_none_rounded,
                            label:
                                ws.isRecordingAudio ? 'Stop Mic' : 'Record Mic',
                            active: ws.isRecordingAudio,
                            chipBg: chipBg,
                            borderColor: borderColor,
                            textPrimary: textPrimary,
                            accentPurple: accentPurple,
                            onTap: () {
                              ctrl.setModality(SearchModality.audio);
                              ctrl.toggleMicRecording();
                            },
                          ),
                          _mediaChip(
                            icon: Icons.audio_file_outlined,
                            label: 'Audio File',
                            chipBg: chipBg,
                            borderColor: borderColor,
                            textPrimary: textPrimary,
                            accentPurple: accentPurple,
                            onTap: () {
                              ctrl.setModality(SearchModality.audio);
                              ctrl.pickAudioFile();
                            },
                          ),
                          _mediaChip(
                            icon: Icons.psychology_rounded,
                            label: ws.useAgent ? 'AI Agent ON' : 'AI Agent OFF',
                            active: ws.useAgent,
                            chipBg: chipBg,
                            borderColor: borderColor,
                            textPrimary: textPrimary,
                            accentPurple: accentPurple,
                            onTap: () => ctrl.setUseAgent(!ws.useAgent),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Positioned(
                  top: 0,
                  child: IgnorePointer(
                    child: Image.asset(
                      'assets.image/owl_home.png',
                      height: 126,
                      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                    ),
                  ),
                ),
              ],
            ),
            if (ws.preSearchConflict.hasConflict) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.warmAmber
                      .withValues(alpha: isDark ? 0.16 : 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.warning_amber_rounded,
                          size: 16,
                          color: AppColors.warmAmber,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'File & Text Mismatch Detected',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: isDark
                                  ? AppColors.warmAmber
                                  : const Color(0xFFB45309),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      ws.preSearchConflict.reason ??
                          'Your attached file and typed prompt appear to refer to different subjects.',
                      style: TextStyle(
                        fontSize: 11.5,
                        height: 1.35,
                        color: textPrimary,
                      ),
                    ),
                    const SizedBox(height: 9),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        GestureDetector(
                          onTap: () => ctrl.searchFileOnly(),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.royalPurple,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: const Text(
                              'Search File Only',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                        GestureDetector(
                          onTap: () => ctrl.searchTextOnly(),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: cardColor,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Text(
                              'Search Text Only',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: textPrimary,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
            if (ws.statusBanner != null) ...[
              const SizedBox(height: 10),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: cardColor,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  ws.statusBanner!,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: accentPurple,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: cardColor,
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: () => ctrl.setDepth(SearchDepth.fastSweep),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              padding: const EdgeInsets.symmetric(
                                vertical: 8,
                                horizontal: 6,
                              ),
                              decoration: BoxDecoration(
                                color: ws.depth == SearchDepth.fastSweep
                                    ? AppColors.royalPurple
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.bolt_rounded,
                                    size: 15,
                                    color: ws.depth == SearchDepth.fastSweep
                                        ? Colors.white
                                        : textPrimary,
                                  ),
                                  const SizedBox(width: 3),
                                  Flexible(
                                    child: Text(
                                      'Fast Sweep',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color:
                                            ws.depth == SearchDepth.fastSweep
                                                ? Colors.white
                                                : textPrimary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: GestureDetector(
                            onTap: () => ctrl.setDepth(SearchDepth.deepDive),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              padding: const EdgeInsets.symmetric(
                                vertical: 8,
                                horizontal: 6,
                              ),
                              decoration: BoxDecoration(
                                color: ws.depth == SearchDepth.deepDive
                                    ? AppColors.royalPurple
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.layers_outlined,
                                    size: 15,
                                    color: ws.depth == SearchDepth.deepDive
                                        ? Colors.white
                                        : textPrimary,
                                  ),
                                  const SizedBox(width: 3),
                                  Flexible(
                                    child: Text(
                                      'Deep Dive',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: ws.depth == SearchDepth.deepDive
                                            ? Colors.white
                                            : textPrimary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                if (ws.isSearching) ...[
                  GestureDetector(
                    onTap: ctrl.cancelActiveSearch,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 11,
                      ),
                      decoration: BoxDecoration(
                        color: cardColor,
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: const Icon(
                        Icons.stop_rounded,
                        size: 18,
                        color: AppColors.crimson,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                GestureDetector(
                  onTap:
                      ws.isPreprocessing ? null : () => ctrl.executeSearch(),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 11,
                    ),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF8B5CF6), AppColors.royalPurple],
                      ),
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.royalPurple.withValues(alpha: 0.25),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (ws.isSearching)
                          const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        else
                          const Icon(
                            Icons.radar_rounded,
                            size: 17,
                            color: Colors.white,
                          ),
                        const SizedBox(width: 6),
                        Text(
                          ws.isSearching ? 'Scanning...' : 'Run ${ws.depth.label}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            if (session == null &&
                ws.rawQuery.isEmpty &&
                !ws.artifact.hasAnyAttachment) ...[
              const SizedBox(height: 18),
              Text(
                'TRY A ZERO-KEY DETECTIVE QUERY',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.7,
                  color: accentPurple,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (mod, label, sample) in _starterExamples)
                    GestureDetector(
                      onTap: () {
                        ctrl.setModality(mod);
                        ctrl.setRawQuery(sample);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: cardColor,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.auto_fix_high_rounded,
                              size: 14,
                              color: accentPurple,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              label,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 20),
              Text(
                'QUICK REVERSE MODES',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.7,
                  color: accentPurple,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _quickModeCard(
                      icon: Icons.image_search_rounded,
                      title: 'Visual Match',
                      subtitle: 'EXIF, SHA-1 & perceptual lookup',
                      cardColor: cardColor,
                      chipBg: chipBg,
                      borderColor: borderColor,
                      textPrimary: textPrimary,
                      textSecondary: textSecondary,
                      accentPurple: accentPurple,
                      onTap: () {
                        ctrl.setModality(SearchModality.image);
                        ctrl.pickImage(source: ImageSource.gallery);
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _quickModeCard(
                      icon: Icons.movie_filter_rounded,
                      title: 'Scene Hunter',
                      subtitle: 'Extract keyframes & trace anime/film',
                      cardColor: cardColor,
                      chipBg: chipBg,
                      borderColor: borderColor,
                      textPrimary: textPrimary,
                      textSecondary: textSecondary,
                      accentPurple: accentPurple,
                      onTap: () {
                        ctrl.setModality(SearchModality.video);
                        ctrl.pickVideo();
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _quickModeCard(
                      icon: Icons.picture_as_pdf_rounded,
                      title: 'Paper & Citation',
                      subtitle: 'CrossRef, OpenAlex & arXiv PDFs',
                      cardColor: cardColor,
                      chipBg: chipBg,
                      borderColor: borderColor,
                      textPrimary: textPrimary,
                      textSecondary: textSecondary,
                      accentPurple: accentPurple,
                      onTap: () {
                        ctrl.setModality(SearchModality.pdf);
                        ctrl.pickDocument();
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _quickModeCard(
                      icon: Icons.tag_rounded,
                      title: 'OSINT & Hashes',
                      subtitle: 'DOI, ISBN, IP, CVE & SHA-256',
                      cardColor: cardColor,
                      chipBg: chipBg,
                      borderColor: borderColor,
                      textPrimary: textPrimary,
                      textSecondary: textSecondary,
                      accentPurple: accentPurple,
                      onTap: () {
                        ctrl.setModality(SearchModality.exactText);
                        _queryFocusNode.requestFocus();
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              GestureDetector(
                onTap: () => context.push('/providers'),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: cardColor,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: chipBg,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          Icons.shield_outlined,
                          color: accentPurple,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '$activeEngines / $totalEngines Engines Armed',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              relayOn
                                  ? 'Ephemeral URL Relay ON • Tap to configure keys'
                                  : 'Strict Local-Only Vault • Tap to unlock optional APIs',
                              style: TextStyle(
                                fontSize: 11,
                                color: textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        color: accentPurple,
                      ),
                    ],
                  ),
                ),
              ),
            ],
            if (session != null) ...[
              if (session.agentReport != null) ...[
                const SizedBox(height: 16),
                AgentVerdictCard(
                  report: session.agentReport!,
                  onRunFollowUp: ctrl.runAgentFollowUp,
                  onSearchFileOnly: ws.artifact.hasAnyAttachment
                      ? ctrl.searchFileOnly
                      : null,
                  onSearchTextOnly: ws.rawQuery.trim().isNotEmpty
                      ? ctrl.searchTextOnly
                      : null,
                ),
              ],
              const SizedBox(height: 16),
              LiveEngineRadar(
                statuses: session.providerStatuses,
                isSearching: ws.isSearching,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Streaming Consensus Hits (${session.results.length})',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: textPrimary,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => context.push('/results'),
                    child: const Text('Full Inspector →'),
                  ),
                ],
              ),
              if (session.results.isEmpty && !ws.isSearching)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: cardColor,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Text(
                    'No hits returned across active engines. Try broadening your description clues, enabling Deep Dive, or adding free API keys in the Provider Vault.',
                    style: TextStyle(fontSize: 12.5, color: textSecondary),
                  ),
                )
              else if (session.results.isNotEmpty) ...[
                ConsensusHeroCard(
                  result: session.results.first,
                  activeEngineTotal: session.activeEngineCount,
                ),
                const SizedBox(height: 8),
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
                      style: OutlinedButton.styleFrom(
                        backgroundColor: cardColor,
                        side: BorderSide.none,
                      ),
                      onPressed: () => context.push('/results'),
                      icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                      label: Text(
                        'View all ${session.results.length} ranked results',
                      ),
                    ),
                  ),
              ],
            ] else ...[
              historyAsync.when(
                loading: () => const SizedBox.shrink(),
                error: (_, __) => const SizedBox.shrink(),
                data: (hState) {
                  final recent = hState.sessions.take(2).toList();
                  if (recent.isEmpty) return const SizedBox.shrink();
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 20),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Recent Searches',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: textPrimary,
                            ),
                          ),
                          GestureDetector(
                            onTap: () => context.go('/vault'),
                            child: Text(
                              'See all',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: accentPurple,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          for (int i = 0; i < recent.length; i++) ...[
                            if (i > 0) const SizedBox(width: 12),
                            Expanded(
                              child: GestureDetector(
                                onTap: () {
                                  ctrl.loadSession(recent[i]);
                                  context.push('/results');
                                },
                                child: Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: cardColor,
                                    borderRadius: BorderRadius.circular(18),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        recent[i]
                                            .request
                                            .modality
                                            .pillLabel
                                            .toUpperCase(),
                                        style: TextStyle(
                                          fontSize: 9,
                                          fontWeight: FontWeight.w800,
                                          color: accentPurple,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        recent[i].request.displaySummary,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w800,
                                          color: textPrimary,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '${recent[i].results.length} sources found',
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          color: textMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _quickModeCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color cardColor,
    required Color chipBg,
    required Color borderColor,
    required Color textPrimary,
    required Color textSecondary,
    required Color accentPurple,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: chipBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 18, color: accentPurple),
            ),
            const SizedBox(height: 10),
            Text(
              title,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: textPrimary,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                height: 1.3,
                color: textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  IconData _modalityIcon(SearchModality mod) {
    switch (mod) {
      case SearchModality.description:
        return Icons.psychology_alt_outlined;
      case SearchModality.image:
        return Icons.image_search_outlined;
      case SearchModality.video:
        return Icons.video_library_outlined;
      case SearchModality.pdf:
      case SearchModality.document:
        return Icons.picture_as_pdf_outlined;
      case SearchModality.audio:
        return Icons.graphic_eq_rounded;
      case SearchModality.exactText:
        return Icons.tag_rounded;
    }
  }

  Widget _mediaChip({
    required IconData icon,
    required String label,
    bool active = false,
    required Color chipBg,
    required Color borderColor,
    required Color textPrimary,
    required Color accentPurple,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: active ? AppColors.royalPurple : chipBg,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: active ? Colors.white : accentPurple,
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: active ? Colors.white : textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}