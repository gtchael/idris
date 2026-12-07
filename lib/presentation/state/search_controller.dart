import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';

import '../../core/utils/cross_modal_conflict.dart';
import '../../domain/models/extracted_artifact.dart';
import '../../domain/models/fused_result.dart';
import '../../domain/models/search_modality.dart';
import '../../domain/models/search_request.dart';
import '../../domain/models/search_session.dart';
import 'history_controller.dart';
import 'vault_controller.dart';

enum SmartResultTab {
  allRanked('All Ranked'),
  exactMatches('Exact Matches'),
  visualMedia('Visual & Media'),
  pdfsPapers('PDFs & Papers'),
  discussions('Discussions'),
  archives('Archives'),
  byEngine('By Engine');

  final String label;
  const SmartResultTab(this.label);
}

class SearchWorkspaceState {
  final SearchModality modality;
  final SearchDepth depth;
  final bool useAgent;
  final String rawQuery;
  final ExtractedArtifact artifact;
  final bool isPreprocessing;
  final bool isSearching;
  final bool isRecordingAudio;
  final SearchSession? activeSession;
  final SmartResultTab selectedTab;
  final String? selectedEngineId;
  final String? statusBanner;

  const SearchWorkspaceState({
    this.modality = SearchModality.description,
    this.depth = SearchDepth.deepDive,
    this.useAgent = true,
    this.rawQuery = '',
    this.artifact = const ExtractedArtifact(),
    this.isPreprocessing = false,
    this.isSearching = false,
    this.isRecordingAudio = false,
    this.activeSession,
    this.selectedTab = SmartResultTab.allRanked,
    this.selectedEngineId,
    this.statusBanner,
  });

  List<FusedResult> get filteredResults {
    final all = activeSession?.results ?? const [];
    if (all.isEmpty) return const [];

    switch (selectedTab) {
      case SmartResultTab.allRanked:
        return all;
      case SmartResultTab.exactMatches:
        return all
            .where((r) => r.isExactIdentifierMatch || r.confidenceScore >= 78)
            .toList();
      case SmartResultTab.visualMedia:
        return all
            .where(
              (r) =>
                  r.category == ResultCategory.visualMedia ||
                  r.thumbnailUrl != null,
            )
            .toList();
      case SmartResultTab.pdfsPapers:
        return all
            .where(
              (r) =>
                  r.category == ResultCategory.pdfPaper ||
                  r.category == ResultCategory.book ||
                  r.canonicalUrl.toLowerCase().endsWith('.pdf'),
            )
            .toList();
      case SmartResultTab.discussions:
        return all
            .where((r) => r.category == ResultCategory.discussion)
            .toList();
      case SmartResultTab.archives:
        return all
            .where((r) => r.category == ResultCategory.archive)
            .toList();
      case SmartResultTab.byEngine:
        if (selectedEngineId == null || selectedEngineId!.isEmpty) return all;
        return all
            .where((r) => r.matchedByProviders.contains(selectedEngineId))
            .toList();
    }
  }

  CrossModalConflictResult get preSearchConflict =>
      CrossModalConflictAnalyzer.analyzePreSearch(
        artifact: artifact,
        rawQuery: rawQuery,
      );

  SearchWorkspaceState copyWith({
    SearchModality? modality,
    SearchDepth? depth,
    bool? useAgent,
    String? rawQuery,
    ExtractedArtifact? artifact,
    bool clearArtifact = false,
    bool? isPreprocessing,
    bool? isSearching,
    bool? isRecordingAudio,
    SearchSession? activeSession,
    bool clearActiveSession = false,
    SmartResultTab? selectedTab,
    String? selectedEngineId,
    bool clearSelectedEngine = false,
    String? statusBanner,
    bool clearStatusBanner = false,
  }) {
    return SearchWorkspaceState(
      modality: modality ?? this.modality,
      depth: depth ?? this.depth,
      useAgent: useAgent ?? this.useAgent,
      rawQuery: rawQuery ?? this.rawQuery,
      artifact: clearArtifact
          ? const ExtractedArtifact()
          : (artifact ?? this.artifact),
      isPreprocessing: isPreprocessing ?? this.isPreprocessing,
      isSearching: isSearching ?? this.isSearching,
      isRecordingAudio: isRecordingAudio ?? this.isRecordingAudio,
      activeSession:
          clearActiveSession ? null : (activeSession ?? this.activeSession),
      selectedTab: selectedTab ?? this.selectedTab,
      selectedEngineId: clearSelectedEngine
          ? null
          : (selectedEngineId ?? this.selectedEngineId),
      statusBanner:
          clearStatusBanner ? null : (statusBanner ?? this.statusBanner),
    );
  }
}

class SearchController extends Notifier<SearchWorkspaceState> {
  final ImagePicker _imagePicker = ImagePicker();
  CancelToken? _activeCancelToken;
  StreamSubscription<SearchSession>? _searchSub;
  String? _activeSearchId;

  @override
  SearchWorkspaceState build() {
    ref.onDispose(() {
      _activeCancelToken?.cancel();
      _searchSub?.cancel();
    });
    return const SearchWorkspaceState();
  }

  static bool _isFileModality(SearchModality m) =>
      m == SearchModality.image ||
      m == SearchModality.video ||
      m == SearchModality.audio ||
      m == SearchModality.pdf ||
      m == SearchModality.document;

  static bool _areCompatibleFileModalities(
    SearchModality attached,
    SearchModality target,
  ) {
    if (attached == target) return true;
    final docGroup = {SearchModality.pdf, SearchModality.document};
    return docGroup.contains(attached) && docGroup.contains(target);
  }

  void setModality(SearchModality modality) {
    final attachedMod = state.artifact.inferredFileModality;
    if (attachedMod != null &&
        _isFileModality(modality) &&
        !_areCompatibleFileModalities(attachedMod, modality)) {
      state = state.copyWith(
        modality: modality,
        clearArtifact: true,
        clearActiveSession: true,
        statusBanner:
            'Cleared previous ${attachedMod.pillLabel} attachment when switching to ${modality.pillLabel} mode.',
      );
      return;
    }
    state = state.copyWith(
      modality: modality,
      artifact: state.artifact.resetDerivedAnalysis(),
      clearStatusBanner: true,
    );
  }

  void setDepth(SearchDepth depth) {
    state = state.copyWith(depth: depth);
  }

  void setUseAgent(bool enabled) {
    state = state.copyWith(useAgent: enabled);
  }

  Future<bool> runAgentFollowUp(String query) async {
    state = state.copyWith(
      modality: SearchModality.description,
      rawQuery: query,
      useAgent: true,
      clearArtifact: true,
      clearActiveSession: true,
      clearStatusBanner: true,
    );
    return executeSearch(bypassCache: true);
  }

  /// Resolves a file-vs-text conflict by clearing the conflicting text prompt
  /// and searching strictly using the attached file.
  Future<bool> searchFileOnly() async {
    if (!state.artifact.hasAnyAttachment) return false;
    final fileMod = state.artifact.inferredFileModality ?? state.modality;
    state = state.copyWith(
      modality: fileMod,
      rawQuery: '',
      artifact: state.artifact.resetDerivedAnalysis(),
      clearActiveSession: true,
      clearStatusBanner: true,
    );
    return executeSearch(bypassCache: true);
  }

  /// Resolves a file-vs-text conflict by removing the attached file and
  /// searching strictly using the typed text prompt.
  Future<bool> searchTextOnly() async {
    if (state.rawQuery.trim().isEmpty) return false;
    state = state.copyWith(
      modality: SearchModality.description,
      clearArtifact: true,
      clearActiveSession: true,
      clearStatusBanner: true,
    );
    return executeSearch(bypassCache: true);
  }

  void setRawQuery(String query) {
    state = state.copyWith(
      rawQuery: query,
      artifact: state.artifact.resetDerivedAnalysis(),
      clearStatusBanner: true,
    );
  }

  void setResultTab(SmartResultTab tab, {String? engineId}) {
    state = state.copyWith(
      selectedTab: tab,
      selectedEngineId: engineId,
      clearSelectedEngine: tab != SmartResultTab.byEngine,
    );
  }

  void clearAttachment() {
    state = state.copyWith(clearArtifact: true, clearStatusBanner: true);
  }

  Future<void> pickImage({required ImageSource source}) async {
    try {
      final picked = await _imagePicker.pickImage(
        source: source,
        imageQuality: 92,
      );
      if (picked == null) return;

      state = state.copyWith(
        modality: SearchModality.image,
        isPreprocessing: true,
        statusBanner: 'Extracting EXIF, perceptual hash & on-device OCR...',
      );

      final bytes = await picked.readAsBytes();
      final processed = await ref.read(imagePreprocessorProvider).processImage(
            bytes: bytes,
            filePath: kIsWeb ? null : picked.path,
            fileName: picked.name,
          );

      state = state.copyWith(
        artifact: processed,
        isPreprocessing: false,
        clearStatusBanner: true,
      );
    } catch (e) {
      state = state.copyWith(
        isPreprocessing: false,
        statusBanner: 'Could not read image: $e',
      );
    }
  }

  Future<void> cropCurrentImage(BuildContext context) async {
    final path = state.artifact.primaryFilePath;
    if (kIsWeb || path == null || path.isEmpty) return;

    final croppedPath = await ref
        .read(imagePreprocessorProvider)
        .cropImageInteractively(context, path);
    if (croppedPath == null || croppedPath == path) return;

    state = state.copyWith(
      isPreprocessing: true,
      statusBanner: 'Re-indexing cropped visual region...',
    );

    final bytes = await File(croppedPath).readAsBytes();
    final processed = await ref.read(imagePreprocessorProvider).processImage(
          bytes: bytes,
          filePath: croppedPath,
          fileName: state.artifact.fileName,
        );

    state = state.copyWith(
      artifact: processed,
      isPreprocessing: false,
      clearStatusBanner: true,
    );
  }

  Future<void> pickVideo() async {
    try {
      String? filePath;
      Uint8List? bytes;
      String? fileName;

      // Use FilePicker on Web and Desktop for reliable video selection across
      // mp4/mov/webm/mkv, and ImagePicker gallery on Android/iOS.
      final useFilePicker = kIsWeb ||
          defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.linux;

      if (useFilePicker) {
        final file = await FilePicker.pickFile(
          type: FileType.custom,
          allowedExtensions: const [
            'mp4',
            'mov',
            'webm',
            'mkv',
            'm4v',
            'avi',
            '3gp',
            'ogg',
          ],
        );
        if (file == null) return;
        fileName = file.name;
        if (kIsWeb) {
          bytes = await file.readAsBytes();
        } else {
          filePath = file.path;
          if (filePath == null || filePath.isEmpty) {
            bytes = await file.readAsBytes();
          }
        }
      } else {
        final picked = await _imagePicker.pickVideo(
          source: ImageSource.gallery,
        );
        if (picked == null) return;
        filePath = picked.path;
        fileName = picked.name;
      }

      state = state.copyWith(
        modality: SearchModality.video,
        isPreprocessing: true,
        statusBanner: 'Extracting video keyframes & running frame OCR...',
      );

      final processed = await ref.read(videoPreprocessorProvider).processVideo(
            filePath: filePath,
            rawBytes: bytes,
            fileName: fileName,
          );

      if (processed.keyframes.isEmpty && processed.primaryBytes == null) {
        final label = fileName.isNotEmpty ? fileName : 'this video';
        state = state.copyWith(
          artifact: processed,
          isPreprocessing: false,
          statusBanner:
              'Could not extract frames from $label. Try an MP4/WebM clip or upload a screenshot.',
        );
        return;
      }

      state = state.copyWith(
        artifact: processed,
        isPreprocessing: false,
        statusBanner:
            'Extracted ${processed.keyframes.length} video keyframe${processed.keyframes.length == 1 ? '' : 's'} — ready to search.',
      );
    } catch (e) {
      state = state.copyWith(
        isPreprocessing: false,
        statusBanner: 'Video preprocessing failed: $e',
      );
    }
  }

  void toggleKeyframeSelection(int index) {
    final updated = state.artifact.keyframes.map((kf) {
      if (kf.index == index) {
        return kf.copyWith(selected: !kf.selected);
      }
      return kf;
    }).toList();
    state = state.copyWith(
      artifact: state.artifact.copyWith(keyframes: updated),
    );
  }

  Future<void> pickDocument() async {
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const ['pdf', 'docx', 'txt', 'md'],
      );
      if (file == null) return;

      final isPdf = file.name.toLowerCase().endsWith('.pdf');
      state = state.copyWith(
        modality: isPdf ? SearchModality.pdf : SearchModality.document,
        isPreprocessing: true,
        statusBanner:
            'Parsing document metadata, DOIs, ISBNs, arXiv IDs & citations...',
      );

      final bytes = await file.readAsBytes();

      final processed =
          await ref.read(documentPreprocessorProvider).processDocument(
                bytes: bytes,
                fileName: file.name,
                filePath: file.path,
              );

      state = state.copyWith(
        artifact: processed,
        isPreprocessing: false,
        clearStatusBanner: true,
      );
    } catch (e) {
      state = state.copyWith(
        isPreprocessing: false,
        statusBanner: 'Document extraction failed: $e',
      );
    }
  }

  Future<void> pickAudioFile() async {
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const ['mp3', 'wav', 'm4a', 'aac', 'ogg', 'flac'],
      );
      if (file == null) return;

      state = state.copyWith(
        modality: SearchModality.audio,
        isPreprocessing: true,
        statusBanner: 'Preparing audio fingerprint & metadata...',
      );

      final bytes = await file.readAsBytes();

      final processed =
          await ref.read(audioPreprocessorProvider).processAudioBytes(
                bytes: bytes,
                filePath: file.path,
                fileName: file.name,
              );

      state = state.copyWith(
        artifact: processed,
        isPreprocessing: false,
        clearStatusBanner: true,
      );
    } catch (e) {
      state = state.copyWith(
        isPreprocessing: false,
        statusBanner: 'Audio import failed: $e',
      );
    }
  }

  Future<void> toggleMicRecording() async {
    final audioProc = ref.read(audioPreprocessorProvider);
    if (state.isRecordingAudio) {
      state = state.copyWith(
        isRecordingAudio: false,
        isPreprocessing: true,
        statusBanner: 'Finalizing recorded audio clip...',
      );
      final artifact = await audioProc.stopMicRecording();
      state = state.copyWith(
        artifact: artifact ?? state.artifact,
        isPreprocessing: false,
        clearStatusBanner: true,
      );
    } else {
      final started = await audioProc.startMicRecording();
      if (!started) {
        state = state.copyWith(
          statusBanner: 'Microphone permission denied or unavailable.',
        );
        return;
      }
      state = state.copyWith(
        modality: SearchModality.audio,
        isRecordingAudio: true,
        statusBanner: 'Recording microphone clip (tap Stop after 10–15s)...',
      );
    }
  }

  Future<bool> executeSearch({bool bypassCache = false}) async {
    if (state.rawQuery.trim().isEmpty && !state.artifact.hasAnyAttachment) {
      state = state.copyWith(
        statusBanner:
            'Enter a description, quote, or URL — or attach an image, video, PDF, or audio clip.',
      );
      return false;
    }

    _activeCancelToken?.cancel();
    await _searchSub?.cancel();

    final cancelToken = CancelToken();
    _activeCancelToken = cancelToken;

    // Always strip derived searchPlan / textOsint from any prior search so a new
    // prompt never reuses the previous prompt's plan or results.
    final freshArtifact = state.artifact.resetDerivedAnalysis();
    final attachedMod = freshArtifact.inferredFileModality;
    final effectiveModality =
        attachedMod != null &&
                (state.modality == SearchModality.description ||
                    state.modality == SearchModality.exactText)
            ? attachedMod
            : state.modality;

    final request = SearchRequest(
      id: const Uuid().v4(),
      modality: effectiveModality,
      depth: state.depth,
      rawQuery: state.rawQuery,
      artifact: freshArtifact,
      createdAt: DateTime.now(),
      useAgent: state.useAgent,
    );
    _activeSearchId = request.id;

    state = state.copyWith(
      modality: effectiveModality,
      artifact: freshArtifact,
      clearActiveSession: true,
      isSearching: true,
      selectedTab: SmartResultTab.allRanked,
      clearSelectedEngine: true,
      clearStatusBanner: true,
    );

    final stream = ref.read(searchOrchestratorProvider).executeSearch(
          request,
          cancelToken: cancelToken,
          bypassCache: bypassCache,
        );

    _searchSub = stream.listen(
      (session) {
        if (_activeSearchId != request.id) return;
        // Preserve relayedImageUrl for Web Handoff without leaking stale
        // searchPlan / textOsint into future prompts.
        final relayedUrl = session.request.artifact.relayedImageUrl;
        final syncedArtifact = (relayedUrl != null &&
                relayedUrl.isNotEmpty &&
                state.artifact.hasAnyAttachment &&
                state.artifact.perceptualHash ==
                    session.request.artifact.perceptualHash)
            ? state.artifact.copyWith(relayedImageUrl: relayedUrl)
            : state.artifact;

        state = state.copyWith(
          activeSession: session,
          artifact: syncedArtifact,
          isSearching: !session.isComplete,
        );
        if (session.isComplete) {
          ref.read(historyControllerProvider.notifier).refresh();
        }
      },
      onError: (Object err) {
        if (_activeSearchId != request.id) return;
        state = state.copyWith(
          isSearching: false,
          statusBanner: 'Search interrupted: $err',
        );
      },
      onDone: () {
        if (_activeSearchId != request.id) return;
        state = state.copyWith(isSearching: false);
      },
    );

    return true;
  }

  void cancelActiveSearch() {
    _activeCancelToken?.cancel();
    _searchSub?.cancel();
    state = state.copyWith(isSearching: false);
  }

  void loadSession(SearchSession session) {
    state = state.copyWith(
      modality: session.request.modality,
      depth: session.request.depth,
      useAgent: session.request.useAgent,
      rawQuery: session.request.rawQuery,
      artifact: session.request.artifact,
      activeSession: session,
      isSearching: false,
      selectedTab: SmartResultTab.allRanked,
      clearSelectedEngine: true,
    );
  }

  /// Ensures a public ephemeral URL exists when the user taps external Web Handoff
  /// (Google Lens Web, Yandex Web, TinEye Web, Bing Visual) on a local image.
  Future<String?> ensureRelayedImageUrlForHandoff() async {
    final existing = state.activeSession?.request.effectiveImageUrl ??
        state.artifact.relayedImageUrl;
    if (existing != null && existing.isNotEmpty) return existing;

    final bytes = state.activeSession?.request.effectiveImageBytes ??
        state.artifact.primaryBytes;
    if (bytes == null) return null;

    final relayEnabled =
        await ref.read(secureVaultServiceProvider).isEphemeralRelayEnabled();
    if (!relayEnabled) return null;

    final imgbb = await ref.read(secureVaultServiceProvider).getImgbbKey();
    final url = await ref.read(imageRelayServiceProvider).uploadEphemeralImage(
          imageBytes: bytes,
          imgbbApiKey: imgbb,
        );
    if (url != null) {
      final updatedArtifact = state.artifact.copyWith(relayedImageUrl: url);
      state = state.copyWith(artifact: updatedArtifact);
    }
    return url;
  }
}

final searchControllerProvider =
    NotifierProvider<SearchController, SearchWorkspaceState>(
  SearchController.new,
);
