import 'dart:typed_data';

import 'extracted_artifact.dart';
import 'search_modality.dart';

/// Unified multimodal search request dispatched to the SearchOrchestrator.
class SearchRequest {
  final String id;
  final SearchModality modality;
  final SearchDepth depth;
  final String rawQuery;
  final ExtractedArtifact artifact;
  final DateTime createdAt;
  final bool useAgent;

  const SearchRequest({
    required this.id,
    required this.modality,
    required this.depth,
    required this.rawQuery,
    this.artifact = const ExtractedArtifact(),
    required this.createdAt,
    this.useAgent = true,
  });

  SearchRequest copyWith({
    SearchModality? modality,
    SearchDepth? depth,
    String? rawQuery,
    ExtractedArtifact? artifact,
    bool? useAgent,
  }) {
    return SearchRequest(
      id: id,
      modality: modality ?? this.modality,
      depth: depth ?? this.depth,
      rawQuery: rawQuery ?? this.rawQuery,
      artifact: artifact ?? this.artifact,
      createdAt: createdAt,
      useAgent: useAgent ?? this.useAgent,
    );
  }

  /// Best concise text query for single-query APIs.
  String get primaryQuery {
    final trimmed = rawQuery.trim();
    if (artifact.searchPlan != null &&
        artifact.searchPlan!.semanticQuery.trim().isNotEmpty) {
      return artifact.searchPlan!.semanticQuery.trim();
    }
    if (trimmed.isNotEmpty && !trimmed.startsWith('http')) {
      return trimmed;
    }
    if (artifact.documentMetadata?.title != null &&
        artifact.documentMetadata!.title!.trim().isNotEmpty) {
      return artifact.documentMetadata!.title!.trim();
    }
    if (artifact.ocrText != null && artifact.ocrText!.trim().isNotEmpty) {
      final words = artifact.ocrText!
          .trim()
          .replaceAll(RegExp(r'\s+'), ' ')
          .split(' ');
      return words.take(12).join(' ');
    }
    if (artifact.documentMetadata != null &&
        artifact.documentMetadata!.distinctiveSentences.isNotEmpty) {
      return artifact.documentMetadata!.distinctiveSentences.first;
    }
    if (artifact.fileName != null && artifact.fileName!.isNotEmpty) {
      return artifact.fileName!
          .replaceAll(RegExp(r'\.[a-zA-Z0-9]+$'), '')
          .replaceAll(RegExp(r'[_\-]+'), ' ')
          .trim();
    }
    return trimmed;
  }

  /// Candidate entity names/titles hypothesized by the Search Agent.
  List<String> get candidateQueries {
    final names = artifact.searchPlan?.candidateNames ?? const [];
    final deduped = <String>[];
    final seen = <String>{};
    for (final name in names) {
      final clean = name.trim();
      if (clean.isNotEmpty && seen.add(clean.toLowerCase())) {
        deduped.add(clean);
      }
    }
    return deduped;
  }

  /// Ordered list of expanded search queries for multi-angle Deep Dive fan-out.
  List<String> get expandedQueries {
    final queries = <String>[];
    final plan = artifact.searchPlan;
    if (plan != null) {
      queries.addAll(plan.candidateNames.where((q) => q.trim().isNotEmpty));
      queries.addAll(plan.verificationQueries.where((q) => q.trim().isNotEmpty));
      if (plan.semanticQuery.trim().isNotEmpty) {
        queries.add(plan.semanticQuery.trim());
      }
      queries.addAll(plan.exactDorkQueries.where((q) => q.trim().isNotEmpty));
    }
    if (rawQuery.trim().isNotEmpty) {
      queries.add(rawQuery.trim());
    }
    final doc = artifact.documentMetadata;
    if (doc != null) {
      if (doc.title != null && doc.title!.trim().isNotEmpty) {
        queries.add(doc.title!.trim());
      }
      queries.addAll(doc.dois);
      queries.addAll(doc.arxivIds);
      queries.addAll(doc.isbns);
      if (doc.distinctiveSentences.isNotEmpty) {
        queries.add('"${doc.distinctiveSentences.first}"');
      }
    }
    if (artifact.ocrText != null && artifact.ocrText!.trim().isNotEmpty) {
      final cleanOcr = artifact.ocrText!
          .trim()
          .replaceAll(RegExp(r'\s+'), ' ')
          .split(' ')
          .take(14)
          .join(' ');
      if (cleanOcr.length >= 4) {
        queries.add(cleanOcr);
      }
    }
    for (final kf in artifact.keyframes.where((k) => k.selected)) {
      if (kf.ocrText != null && kf.ocrText!.trim().isNotEmpty) {
        queries.add(kf.ocrText!.trim());
      }
    }
    final deduped = <String>[];
    final seen = <String>{};
    for (final q in queries) {
      final norm = q.trim().toLowerCase();
      if (norm.isNotEmpty && seen.add(norm)) {
        deduped.add(q.trim());
      }
    }
    return deduped;
  }

  /// Image bytes from either primary attachment or first selected video keyframe.
  Uint8List? get effectiveImageBytes {
    if (modality == SearchModality.image && artifact.primaryBytes != null) {
      return artifact.primaryBytes;
    }
    final selectedFrames =
        artifact.keyframes.where((k) => k.selected).toList();
    if (selectedFrames.isNotEmpty) {
      return selectedFrames.first.bytes;
    }
    if (artifact.keyframes.isNotEmpty) {
      return artifact.keyframes.first.bytes;
    }
    if (modality == SearchModality.video && artifact.primaryBytes != null) {
      return artifact.primaryBytes;
    }
    return null;
  }

  /// Public image URL (either pasted directly by user or uploaded via Ephemeral Image Relay).
  String? get effectiveImageUrl {
    if (artifact.relayedImageUrl != null &&
        artifact.relayedImageUrl!.trim().isNotEmpty) {
      return artifact.relayedImageUrl!.trim();
    }
    final trimmed = rawQuery.trim();
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      final lower = trimmed.toLowerCase();
      if (modality == SearchModality.image ||
          lower.endsWith('.jpg') ||
          lower.endsWith('.jpeg') ||
          lower.endsWith('.png') ||
          lower.endsWith('.webp') ||
          lower.endsWith('.gif')) {
        return trimmed;
      }
    }
    return null;
  }

  /// Human-readable summary label for history cards and headers.
  String get displaySummary {
    if (rawQuery.trim().isNotEmpty) return rawQuery.trim();
    if (artifact.documentMetadata?.title != null &&
        artifact.documentMetadata!.title!.trim().isNotEmpty) {
      return artifact.documentMetadata!.title!.trim();
    }
    if (artifact.fileName != null && artifact.fileName!.isNotEmpty) {
      return '${modality.pillLabel}: ${artifact.fileName}';
    }
    return '${modality.pillLabel} Search';
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'modality': modality.name,
        'depth': depth.name,
        'rawQuery': rawQuery,
        'artifact': artifact.toJson(),
        'createdAt': createdAt.toIso8601String(),
        'useAgent': useAgent,
      };

  factory SearchRequest.fromJson(Map<String, dynamic> json) {
    return SearchRequest(
      id: (json['id'] as String?) ?? '',
      modality: SearchModality.values.firstWhere(
        (m) => m.name == json['modality'],
        orElse: () => SearchModality.description,
      ),
      depth: SearchDepth.values.firstWhere(
        (d) => d.name == json['depth'],
        orElse: () => SearchDepth.deepDive,
      ),
      rawQuery: (json['rawQuery'] as String?) ?? '',
      artifact: json['artifact'] != null
          ? ExtractedArtifact.fromJson(
              Map<String, dynamic>.from(json['artifact'] as Map),
            )
          : const ExtractedArtifact(),
      createdAt: DateTime.tryParse((json['createdAt'] as String?) ?? '') ??
          DateTime.now(),
      useAgent: (json['useAgent'] as bool?) ?? true,
    );
  }
}
