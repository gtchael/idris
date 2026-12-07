import 'dart:convert';
import 'dart:typed_data';

import 'agent_report.dart';
import 'search_modality.dart';

/// Single extracted video keyframe for visual inspection & batch reverse search.
class VideoKeyframe {
  final int index;
  final int timestampMs;
  final Uint8List bytes;
  final String? tempFilePath;
  final String? perceptualHash;
  final String? ocrText;
  final bool selected;

  const VideoKeyframe({
    required this.index,
    required this.timestampMs,
    required this.bytes,
    this.tempFilePath,
    this.perceptualHash,
    this.ocrText,
    this.selected = true,
  });

  VideoKeyframe copyWith({
    String? ocrText,
    bool? selected,
    String? tempFilePath,
    String? perceptualHash,
  }) {
    return VideoKeyframe(
      index: index,
      timestampMs: timestampMs,
      bytes: bytes,
      tempFilePath: tempFilePath ?? this.tempFilePath,
      perceptualHash: perceptualHash ?? this.perceptualHash,
      ocrText: ocrText ?? this.ocrText,
      selected: selected ?? this.selected,
    );
  }

  String get formattedTimestamp {
    final totalSeconds = timestampMs ~/ 1000;
    final mins = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final secs = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  Map<String, dynamic> toJson() => {
        'index': index,
        'timestampMs': timestampMs,
        'perceptualHash': perceptualHash,
        'ocrText': ocrText,
        'selected': selected,
      };
}

/// Metadata and identifiers lifted locally from PDF, DOCX, TXT, or MD documents.
class DocumentMetadata {
  final String? title;
  final String? author;
  final String? creationDate;
  final int? pageCount;
  final String extractedTextSample;
  final List<String> distinctiveSentences;
  final List<String> dois;
  final List<String> isbns;
  final List<String> arxivIds;

  const DocumentMetadata({
    this.title,
    this.author,
    this.creationDate,
    this.pageCount,
    this.extractedTextSample = '',
    this.distinctiveSentences = const [],
    this.dois = const [],
    this.isbns = const [],
    this.arxivIds = const [],
  });

  Map<String, dynamic> toJson() => {
        'title': title,
        'author': author,
        'creationDate': creationDate,
        'pageCount': pageCount,
        'extractedTextSample': extractedTextSample,
        'distinctiveSentences': distinctiveSentences,
        'dois': dois,
        'isbns': isbns,
        'arxivIds': arxivIds,
      };

  factory DocumentMetadata.fromJson(Map<String, dynamic> json) {
    return DocumentMetadata(
      title: json['title'] as String?,
      author: json['author'] as String?,
      creationDate: json['creationDate'] as String?,
      pageCount: json['pageCount'] as int?,
      extractedTextSample: (json['extractedTextSample'] as String?) ?? '',
      distinctiveSentences:
          List<String>.from(json['distinctiveSentences'] as List? ?? const []),
      dois: List<String>.from(json['dois'] as List? ?? const []),
      isbns: List<String>.from(json['isbns'] as List? ?? const []),
      arxivIds: List<String>.from(json['arxivIds'] as List? ?? const []),
    );
  }
}

/// Metadata for recorded or imported audio clips.
class AudioClipMetadata {
  final String? filePath;
  final Uint8List? bytes;
  final String format;
  final int? durationSeconds;
  final bool recordedFromMic;

  const AudioClipMetadata({
    this.filePath,
    this.bytes,
    required this.format,
    this.durationSeconds,
    this.recordedFromMic = false,
  });

  Map<String, dynamic> toJson() => {
        'filePath': filePath,
        'format': format,
        'durationSeconds': durationSeconds,
        'recordedFromMic': recordedFromMic,
      };

  factory AudioClipMetadata.fromJson(Map<String, dynamic> json) {
    return AudioClipMetadata(
      filePath: json['filePath'] as String?,
      format: (json['format'] as String?) ?? 'm4a',
      durationSeconds: json['durationSeconds'] as int?,
      recordedFromMic: (json['recordedFromMic'] as bool?) ?? false,
    );
  }
}

/// OSINT & identifier extraction from raw text inputs.
class TextOsintMetadata {
  final List<String> detectedUrls;
  final List<String> dois;
  final List<String> isbns;
  final List<String> arxivIds;
  final List<String> exactQuotes;
  final bool isCodeSnippet;

  const TextOsintMetadata({
    this.detectedUrls = const [],
    this.dois = const [],
    this.isbns = const [],
    this.arxivIds = const [],
    this.exactQuotes = const [],
    this.isCodeSnippet = false,
  });

  Map<String, dynamic> toJson() => {
        'detectedUrls': detectedUrls,
        'dois': dois,
        'isbns': isbns,
        'arxivIds': arxivIds,
        'exactQuotes': exactQuotes,
        'isCodeSnippet': isCodeSnippet,
      };

  factory TextOsintMetadata.fromJson(Map<String, dynamic> json) {
    return TextOsintMetadata(
      detectedUrls:
          List<String>.from(json['detectedUrls'] as List? ?? const []),
      dois: List<String>.from(json['dois'] as List? ?? const []),
      isbns: List<String>.from(json['isbns'] as List? ?? const []),
      arxivIds: List<String>.from(json['arxivIds'] as List? ?? const []),
      exactQuotes: List<String>.from(json['exactQuotes'] as List? ?? const []),
      isCodeSnippet: (json['isCodeSnippet'] as bool?) ?? false,
    );
  }
}

/// Structured output from the Describe-to-Find Query Deconstructor & Search Agent
/// (produced either via Gemini AI Studio or the offline pure-Dart heuristic NLP planner).
class DescriptionSearchPlan {
  final String detectedIntent; // movie_tv, music_audio, paper_pdf, visual_meme, anime_art, code_repo, product, game, book, general_memory
  final bool usedAiPlanner;
  final String plannerEngine;
  final List<String> exactDorkQueries;
  final String semanticQuery;
  final List<String> clueTokens;
  final List<String> targetSubreddits;
  final List<String> extractedYears;
  final String? interpretedMeaning;
  final List<String> candidateNames;
  final List<String> verificationQueries;
  final List<AgentCandidateHypothesis> candidates;

  const DescriptionSearchPlan({
    required this.detectedIntent,
    required this.usedAiPlanner,
    required this.plannerEngine,
    required this.exactDorkQueries,
    required this.semanticQuery,
    required this.clueTokens,
    this.targetSubreddits = const [],
    this.extractedYears = const [],
    this.interpretedMeaning,
    this.candidateNames = const [],
    this.verificationQueries = const [],
    this.candidates = const [],
  });

  String get intentDisplayLabel {
    switch (detectedIntent) {
      case 'movie_tv':
        return 'Film / TV Plot';
      case 'music_audio':
        return 'Song / Music Video';
      case 'paper_pdf':
        return 'Scholarly Paper / PDF';
      case 'visual_meme':
        return 'Meme / Visual Artifact';
      case 'anime_art':
        return 'Anime / Illustration';
      case 'code_repo':
        return 'Software / Code Repo';
      case 'product':
        return 'Physical Object / Product';
      case 'game':
        return 'Video Game';
      case 'book':
        return 'Book / Literature';
      default:
        return 'General Memory Detective';
    }
  }

  Map<String, dynamic> toJson() => {
        'detectedIntent': detectedIntent,
        'usedAiPlanner': usedAiPlanner,
        'plannerEngine': plannerEngine,
        'exactDorkQueries': exactDorkQueries,
        'semanticQuery': semanticQuery,
        'clueTokens': clueTokens,
        'targetSubreddits': targetSubreddits,
        'extractedYears': extractedYears,
        'interpretedMeaning': interpretedMeaning,
        'candidateNames': candidateNames,
        'verificationQueries': verificationQueries,
        'candidates': candidates.map((c) => c.toJson()).toList(),
      };

  factory DescriptionSearchPlan.fromJson(Map<String, dynamic> json) {
    return DescriptionSearchPlan(
      detectedIntent:
          (json['detectedIntent'] as String?) ?? 'general_memory',
      usedAiPlanner: (json['usedAiPlanner'] as bool?) ?? false,
      plannerEngine: (json['plannerEngine'] as String?) ?? 'Heuristic NLP',
      exactDorkQueries:
          List<String>.from(json['exactDorkQueries'] as List? ?? const []),
      semanticQuery: (json['semanticQuery'] as String?) ?? '',
      clueTokens: List<String>.from(json['clueTokens'] as List? ?? const []),
      targetSubreddits:
          List<String>.from(json['targetSubreddits'] as List? ?? const []),
      extractedYears:
          List<String>.from(json['extractedYears'] as List? ?? const []),
      interpretedMeaning: json['interpretedMeaning'] as String?,
      candidateNames:
          List<String>.from(json['candidateNames'] as List? ?? const []),
      verificationQueries:
          List<String>.from(json['verificationQueries'] as List? ?? const []),
      candidates: (json['candidates'] as List? ?? const [])
          .map(
            (e) => AgentCandidateHypothesis.fromJson(
              Map<String, dynamic>.from(e as Map),
            ),
          )
          .toList(),
    );
  }
}

/// Complete forensic intelligence extracted locally before dispatching to search engines.
class ExtractedArtifact {
  final String? primaryFilePath;
  final Uint8List? primaryBytes;
  final String? fileName;
  final String? mimeType;
  final int? fileSizeBytes;
  final String? sha256Hex;
  final String? sha1Hex;
  final String? perceptualHash;
  final Map<String, String> exifData;
  final String? ocrText;
  final List<VideoKeyframe> keyframes;
  final DocumentMetadata? documentMetadata;
  final AudioClipMetadata? audioMetadata;
  final TextOsintMetadata? textOsint;
  final DescriptionSearchPlan? searchPlan;
  final String? relayedImageUrl;

  const ExtractedArtifact({
    this.primaryFilePath,
    this.primaryBytes,
    this.fileName,
    this.mimeType,
    this.fileSizeBytes,
    this.sha256Hex,
    this.sha1Hex,
    this.perceptualHash,
    this.exifData = const {},
    this.ocrText,
    this.keyframes = const [],
    this.documentMetadata,
    this.audioMetadata,
    this.textOsint,
    this.searchPlan,
    this.relayedImageUrl,
  });

  bool get hasAnyAttachment =>
      primaryBytes != null ||
      (primaryFilePath != null && primaryFilePath!.isNotEmpty) ||
      keyframes.isNotEmpty ||
      documentMetadata != null ||
      audioMetadata != null;

  /// Infers the file modality of the currently attached artifact, if any.
  SearchModality? get inferredFileModality {
    if (!hasAnyAttachment) return null;
    if (audioMetadata != null ||
        (mimeType?.toLowerCase().startsWith('audio/') ?? false)) {
      return SearchModality.audio;
    }
    if (keyframes.isNotEmpty ||
        (mimeType?.toLowerCase().startsWith('video/') ?? false)) {
      return SearchModality.video;
    }
    if (documentMetadata != null) {
      final lower = (fileName ?? primaryFilePath ?? '').toLowerCase();
      if (lower.endsWith('.pdf') || (mimeType?.toLowerCase().contains('pdf') ?? false)) {
        return SearchModality.pdf;
      }
      return SearchModality.document;
    }
    if (primaryBytes != null ||
        (mimeType?.toLowerCase().startsWith('image/') ?? false)) {
      return SearchModality.image;
    }
    final lower = (fileName ?? primaryFilePath ?? '').toLowerCase();
    if (lower.endsWith('.mp4') ||
        lower.endsWith('.mov') ||
        lower.endsWith('.webm') ||
        lower.endsWith('.mkv')) {
      return SearchModality.video;
    }
    if (lower.endsWith('.mp3') ||
        lower.endsWith('.wav') ||
        lower.endsWith('.m4a') ||
        lower.endsWith('.flac') ||
        lower.endsWith('.ogg')) {
      return SearchModality.audio;
    }
    if (lower.endsWith('.pdf')) return SearchModality.pdf;
    if (lower.endsWith('.docx') ||
        lower.endsWith('.txt') ||
        lower.endsWith('.md')) {
      return SearchModality.document;
    }
    return SearchModality.image;
  }

  /// Strips query-derived fields ([searchPlan], [textOsint]) so a new search
  /// prompt never reuses the previous prompt's search plan or results.
  ExtractedArtifact resetDerivedAnalysis({bool clearRelayedUrl = false}) {
    return copyWith(
      clearSearchPlan: true,
      clearTextOsint: true,
      clearRelayedImageUrl: clearRelayedUrl,
    );
  }

  ExtractedArtifact copyWith({
    String? primaryFilePath,
    Uint8List? primaryBytes,
    String? fileName,
    String? mimeType,
    int? fileSizeBytes,
    String? sha256Hex,
    String? sha1Hex,
    String? perceptualHash,
    Map<String, String>? exifData,
    String? ocrText,
    List<VideoKeyframe>? keyframes,
    DocumentMetadata? documentMetadata,
    AudioClipMetadata? audioMetadata,
    TextOsintMetadata? textOsint,
    bool clearTextOsint = false,
    DescriptionSearchPlan? searchPlan,
    bool clearSearchPlan = false,
    String? relayedImageUrl,
    bool clearRelayedImageUrl = false,
  }) {
    return ExtractedArtifact(
      primaryFilePath: primaryFilePath ?? this.primaryFilePath,
      primaryBytes: primaryBytes ?? this.primaryBytes,
      fileName: fileName ?? this.fileName,
      mimeType: mimeType ?? this.mimeType,
      fileSizeBytes: fileSizeBytes ?? this.fileSizeBytes,
      sha256Hex: sha256Hex ?? this.sha256Hex,
      sha1Hex: sha1Hex ?? this.sha1Hex,
      perceptualHash: perceptualHash ?? this.perceptualHash,
      exifData: exifData ?? this.exifData,
      ocrText: ocrText ?? this.ocrText,
      keyframes: keyframes ?? this.keyframes,
      documentMetadata: documentMetadata ?? this.documentMetadata,
      audioMetadata: audioMetadata ?? this.audioMetadata,
      textOsint: clearTextOsint ? null : (textOsint ?? this.textOsint),
      searchPlan: clearSearchPlan ? null : (searchPlan ?? this.searchPlan),
      relayedImageUrl: clearRelayedImageUrl
          ? null
          : (relayedImageUrl ?? this.relayedImageUrl),
    );
  }

  Map<String, dynamic> toJson() {
    String? previewBase64;
    if (primaryBytes != null && primaryBytes!.length <= 180 * 1024) {
      previewBase64 = base64Encode(primaryBytes!);
    }
    return {
      'primaryFilePath': primaryFilePath,
      'previewBase64': previewBase64,
      'fileName': fileName,
      'mimeType': mimeType,
      'fileSizeBytes': fileSizeBytes,
      'sha256Hex': sha256Hex,
      'sha1Hex': sha1Hex,
      'perceptualHash': perceptualHash,
      'exifData': exifData,
      'ocrText': ocrText,
      'documentMetadata': documentMetadata?.toJson(),
      'audioMetadata': audioMetadata?.toJson(),
      'textOsint': textOsint?.toJson(),
      'searchPlan': searchPlan?.toJson(),
      'relayedImageUrl': relayedImageUrl,
    };
  }

  factory ExtractedArtifact.fromJson(Map<String, dynamic> json) {
    Uint8List? bytes;
    final b64 = json['previewBase64'] as String?;
    if (b64 != null && b64.isNotEmpty) {
      try {
        bytes = base64Decode(b64);
      } catch (_) {}
    }
    return ExtractedArtifact(
      primaryFilePath: json['primaryFilePath'] as String?,
      primaryBytes: bytes,
      fileName: json['fileName'] as String?,
      mimeType: json['mimeType'] as String?,
      fileSizeBytes: json['fileSizeBytes'] as int?,
      sha256Hex: json['sha256Hex'] as String?,
      sha1Hex: json['sha1Hex'] as String?,
      perceptualHash: json['perceptualHash'] as String?,
      exifData: Map<String, String>.from(json['exifData'] as Map? ?? const {}),
      ocrText: json['ocrText'] as String?,
      documentMetadata: json['documentMetadata'] != null
          ? DocumentMetadata.fromJson(
              Map<String, dynamic>.from(json['documentMetadata'] as Map),
            )
          : null,
      audioMetadata: json['audioMetadata'] != null
          ? AudioClipMetadata.fromJson(
              Map<String, dynamic>.from(json['audioMetadata'] as Map),
            )
          : null,
      textOsint: json['textOsint'] != null
          ? TextOsintMetadata.fromJson(
              Map<String, dynamic>.from(json['textOsint'] as Map),
            )
          : null,
      searchPlan: json['searchPlan'] != null
          ? DescriptionSearchPlan.fromJson(
              Map<String, dynamic>.from(json['searchPlan'] as Map),
            )
          : null,
      relayedImageUrl: json['relayedImageUrl'] as String?,
    );
  }
}
