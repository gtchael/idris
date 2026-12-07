import '../../domain/models/extracted_artifact.dart';
import '../../domain/models/search_modality.dart';
import 'text_similarity.dart';

/// Result of comparing an attached file (image, video, audio, PDF, document)
/// against the user's typed text prompt to detect mismatched/conflicting inputs.
class CrossModalConflictResult {
  final bool hasConflict;
  final String? reason;
  final String? fileSummary;
  final String? textSummary;

  const CrossModalConflictResult({
    required this.hasConflict,
    this.reason,
    this.fileSummary,
    this.textSummary,
  });

  static const CrossModalConflictResult none =
      CrossModalConflictResult(hasConflict: false);
}

/// Detects when a user attaches a file (image, video, audio/MP3, PDF, or doc)
/// while typing a text prompt that asks about a different modality or unrelated
/// subject than what is inside the attached file.
abstract final class CrossModalConflictAnalyzer {
  static const Set<String> _genericHelperTokens = {
    'what',
    'which',
    'where',
    'who',
    'when',
    'how',
    'why',
    'find',
    'identify',
    'search',
    'lookup',
    'check',
    'verify',
    'reverse',
    'source',
    'original',
    'name',
    'title',
    'called',
    'help',
    'please',
    'tell',
    'show',
    'explain',
    'summarize',
    'summary',
    'this',
    'that',
    'here',
    'attached',
    'file',
    'clip',
    'media',
    'thing',
    'movie',
    'film',
    'series',
    'anime',
    'scene',
    'episode',
    'song',
    'track',
    'music',
    'audio',
    'video',
    'image',
    'picture',
    'photo',
    'pic',
    'screenshot',
    'frame',
    'pdf',
    'paper',
    'document',
    'doc',
    'article',
    'book',
    'actor',
    'actress',
    'character',
    'artist',
    'singer',
    'author',
    'from',
    'about',
  };

  static final RegExp _genericFileNamePattern = RegExp(
    r'^(img|vid|pxl|dsc|dji|mov|aud|rec|voice|recording|screenshot|screen|capture|media|image|photo|picture|video|clip|audio|sound|document|doc|file|scan|download|untitled|temp|tmp|query|whatsapp|messenger|fb_img|snapchat|tiktok)[_\-\s0-9]*$',
    caseSensitive: false,
  );

  static const Set<String> _audioIntentWords = {
    'song',
    'lyrics',
    'lyric',
    'mp3',
    'melody',
    'singer',
    'vocalist',
    'album',
    'soundtrack',
    'remix',
    'chorus',
    'bpm',
    'band',
    'rapper',
  };

  static const Set<String> _documentIntentWords = {
    'pdf',
    'arxiv',
    'doi',
    'isbn',
    'thesis',
    'dissertation',
    'journal',
    'citation',
    'research paper',
    'whitepaper',
    'manuscript',
    'preprint',
  };

  static const Set<String> _visualSceneIntentWords = {
    'screenshot',
    'still',
    'frame',
    'poster',
    'wallpaper',
    'painting',
    'artwork',
    'actor',
    'actress',
    'character',
    'scene',
    'anime',
  };

  /// Returns `true` when [rawQuery] is purely a generic instruction like
  /// "what movie is this?" or "find the original source" rather than naming a
  /// distinct subject.
  static bool isGenericHelperQuery(String rawQuery) {
    final subjectTokens = _extractDistinctiveSubjectTokens(rawQuery);
    return subjectTokens.isEmpty;
  }

  /// Extracts distinctive subject tokens from a user's typed text prompt
  /// (excluding stop words and generic lookup phrasing).
  static Set<String> _extractDistinctiveSubjectTokens(String text) {
    final tokens = TextSimilarity.tokenize(text, removeStopWords: true);
    return tokens
        .where((t) => t.length >= 2 && !_genericHelperTokens.contains(t))
        .toSet();
  }

  /// Cleans a descriptive filename (ignoring generic camera/timestamp names).
  static String? _meaningfulFileStem(String? fileName) {
    if (fileName == null || fileName.trim().isEmpty) return null;
    final stem = fileName
        .trim()
        .replaceAll(RegExp(r'\.[a-zA-Z0-9]{1,5}$'), '')
        .replaceAll(RegExp(r'[_\-\.]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (stem.length < 3) return null;
    final compact = stem.replaceAll(' ', '_');
    if (_genericFileNamePattern.hasMatch(compact)) return null;
    // Ignore mostly numeric/hash filenames (e.g. UUIDs or timestamps)
    final letters = RegExp(r'[a-zA-Z]').allMatches(stem).length;
    if (letters < 4 || letters < stem.length * 0.45) return null;
    return stem;
  }

  static bool _hasTokenOverlap(Set<String> promptTokens, Set<String> fileTokens) {
    if (promptTokens.isEmpty || fileTokens.isEmpty) return false;
    for (final pt in promptTokens) {
      if (fileTokens.contains(pt)) return true;
      if (pt.length >= 4) {
        for (final ft in fileTokens) {
          if (ft.length >= 4 && (ft.contains(pt) || pt.contains(ft))) {
            return true;
          }
        }
      }
    }
    return false;
  }

  /// Pre-search local analysis comparing an attached [artifact] against the
  /// user's typed [rawQuery] before hitting external APIs.
  static CrossModalConflictResult analyzePreSearch({
    required ExtractedArtifact artifact,
    required String rawQuery,
  }) {
    final trimmed = rawQuery.trim();
    if (!artifact.hasAnyAttachment || trimmed.isEmpty) {
      return CrossModalConflictResult.none;
    }

    final fileMod = artifact.inferredFileModality;
    if (fileMod == null) return CrossModalConflictResult.none;

    final lowerPrompt = trimmed.toLowerCase();
    final promptTokens = _extractDistinctiveSubjectTokens(trimmed);
    final allPromptTokens =
        TextSimilarity.tokenize(trimmed, removeStopWords: true).toSet();

    // Build textual fingerprint from the file's locally extracted metadata
    final fileTextParts = <String>[];
    String fileLabel = '${fileMod.pillLabel} (${artifact.fileName ?? 'attached file'})';

    final doc = artifact.documentMetadata;
    if (doc != null) {
      if (doc.title != null && doc.title!.trim().isNotEmpty) {
        fileTextParts.add(doc.title!.trim());
        fileLabel = '${fileMod.pillLabel}: "${doc.title!.trim()}"';
      }
      if (doc.author != null && doc.author!.trim().isNotEmpty) {
        fileTextParts.add(doc.author!.trim());
      }
      fileTextParts.addAll(doc.dois);
      fileTextParts.addAll(doc.isbns);
      fileTextParts.addAll(doc.arxivIds);
      fileTextParts.addAll(doc.distinctiveSentences.take(4));
      if (doc.extractedTextSample.trim().isNotEmpty) {
        fileTextParts.add(doc.extractedTextSample.trim());
      }
    }

    if (artifact.ocrText != null && artifact.ocrText!.trim().isNotEmpty) {
      fileTextParts.add(artifact.ocrText!.trim());
      if (doc == null) {
        final shortOcr = artifact.ocrText!.trim().replaceAll(RegExp(r'\s+'), ' ');
        final preview =
            shortOcr.length > 65 ? '${shortOcr.substring(0, 65)}…' : shortOcr;
        fileLabel = '${fileMod.pillLabel} (text in media: "$preview")';
      }
    }

    final meaningfulStem = _meaningfulFileStem(artifact.fileName);
    if (meaningfulStem != null) {
      fileTextParts.add(meaningfulStem);
      if (doc == null && (artifact.ocrText?.trim().isEmpty ?? true)) {
        fileLabel = '${fileMod.pillLabel}: "$meaningfulStem"';
      }
    }

    final fileTokens = TextSimilarity.tokenize(
      fileTextParts.join(' '),
      removeStopWords: true,
    ).toSet();

    // 1. Check explicit modality-vs-intent mismatch (e.g., MP3 attached + "find this PDF paper")
    final asksAudio = _audioIntentWords.any(
      (w) => w.contains(' ')
          ? lowerPrompt.contains(w)
          : allPromptTokens.contains(w),
    );
    final asksDoc = _documentIntentWords.any(
      (w) => w.contains(' ')
          ? lowerPrompt.contains(w)
          : allPromptTokens.contains(w),
    );
    final asksVisualScene = _visualSceneIntentWords.any(
      (w) => w.contains(' ')
          ? lowerPrompt.contains(w)
          : allPromptTokens.contains(w),
    );

    final overlap = _hasTokenOverlap(promptTokens, fileTokens);

    if ((fileMod == SearchModality.pdf || fileMod == SearchModality.document) &&
        asksAudio &&
        !overlap) {
      return CrossModalConflictResult(
        hasConflict: true,
        reason:
            'Your attached file is a ${fileMod.pillLabel}, but your text prompt asks about a song/audio track that does not appear in the document.',
        fileSummary: fileLabel,
        textSummary: trimmed,
      );
    }

    if (fileMod == SearchModality.audio && (asksDoc || asksVisualScene) && !overlap) {
      return CrossModalConflictResult(
        hasConflict: true,
        reason:
            'Your attached file is an Audio clip, but your text prompt asks about a document or visual scene instead.',
        fileSummary: fileLabel,
        textSummary: trimmed,
      );
    }

    if ((fileMod == SearchModality.image || fileMod == SearchModality.video) &&
        asksDoc &&
        !overlap &&
        (artifact.ocrText == null ||
            !artifact.ocrText!.toLowerCase().contains('doi'))) {
      return CrossModalConflictResult(
        hasConflict: true,
        reason:
            'Your attached file is a ${fileMod.pillLabel}, while your text prompt asks for a PDF/research paper that does not match the attached media.',
        fileSummary: fileLabel,
        textSummary: trimmed,
      );
    }

    // 2. Check substantive content mismatch when the file has rich local text
    // (PDF/DOCX extracted content, OCR text, or a clearly descriptive filename)
    final hasRichLocalContent = (doc != null && fileTokens.length >= 4) ||
        (artifact.ocrText != null &&
            TextSimilarity.tokenize(artifact.ocrText!, removeStopWords: true)
                    .length >=
                3) ||
        (fileMod == SearchModality.audio &&
            meaningfulStem != null &&
            fileTokens.length >= 2);

    if (hasRichLocalContent && promptTokens.length >= 2 && !overlap) {
      return CrossModalConflictResult(
        hasConflict: true,
        reason:
            'The text prompt ("$trimmed") appears unrelated to the content of your attached $fileLabel.',
        fileSummary: fileLabel,
        textSummary: trimmed,
      );
    }

    return CrossModalConflictResult.none;
  }

  /// Post-identification conflict check comparing the actual subject identified
  /// from an attached file (e.g. AudD audio match, Stage 1 Google Lens / Vision
  /// visual entities, or PDF title) against the user's typed [rawQuery].
  static CrossModalConflictResult analyzeIdentifiedSubjectAgainstText({
    required SearchModality fileModality,
    required String identifiedFileSubject,
    required List<String> fileEvidenceLabels,
    required String rawQuery,
  }) {
    final trimmed = rawQuery.trim();
    if (trimmed.isEmpty || identifiedFileSubject.trim().isEmpty) {
      return CrossModalConflictResult.none;
    }

    final promptTokens = _extractDistinctiveSubjectTokens(trimmed);
    // Generic helper prompts like "what movie is this?" are never conflicts
    if (promptTokens.length < 2) {
      return CrossModalConflictResult.none;
    }

    final fileTokens = TextSimilarity.tokenize(
      '$identifiedFileSubject ${fileEvidenceLabels.join(' ')}',
      removeStopWords: true,
    ).toSet();

    if (fileTokens.isEmpty) return CrossModalConflictResult.none;

    if (!_hasTokenOverlap(promptTokens, fileTokens)) {
      return CrossModalConflictResult(
        hasConflict: true,
        reason:
            'Input mismatch detected: your attached ${fileModality.pillLabel} matches "$identifiedFileSubject", which differs from your typed prompt ("$trimmed").',
        fileSummary: '${fileModality.pillLabel}: $identifiedFileSubject',
        textSummary: trimmed,
      );
    }

    return CrossModalConflictResult.none;
  }
}
