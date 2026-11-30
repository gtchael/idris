import 'search_modality.dart';

/// Ranked, deduplicated, and clue-verified result produced by [ConsensusFusionEngine].
class FusedResult {
  final String canonicalUrl;
  final String displayUrl;
  final String domain;
  final String title;
  final String snippet;
  final String? thumbnailUrl;
  final ResultCategory category;
  final double rrfScore;
  final double clueOverlapScore;
  final double finalScore;
  final double confidenceScore; // 0.0 .. 100.0%
  final List<String> matchedByProviders;
  final List<String> matchedByProviderNames;
  final List<String> matchedClues;
  final List<String> matchExplanations;
  final bool isExactIdentifierMatch;
  final bool isSpamDemoted;
  final String? doi;
  final String? authorOrCreator;
  final String? publishedDate;
  final Map<String, dynamic> extraMetadata;

  const FusedResult({
    required this.canonicalUrl,
    required this.displayUrl,
    required this.domain,
    required this.title,
    required this.snippet,
    this.thumbnailUrl,
    required this.category,
    required this.rrfScore,
    required this.clueOverlapScore,
    required this.finalScore,
    required this.confidenceScore,
    required this.matchedByProviders,
    required this.matchedByProviderNames,
    this.matchedClues = const [],
    this.matchExplanations = const [],
    this.isExactIdentifierMatch = false,
    this.isSpamDemoted = false,
    this.doi,
    this.authorOrCreator,
    this.publishedDate,
    this.extraMetadata = const {},
  });

  int get consensusCount => matchedByProviders.length;

  Map<String, dynamic> toJson() => {
        'canonicalUrl': canonicalUrl,
        'displayUrl': displayUrl,
        'domain': domain,
        'title': title,
        'snippet': snippet,
        'thumbnailUrl': thumbnailUrl,
        'category': category.name,
        'rrfScore': rrfScore,
        'clueOverlapScore': clueOverlapScore,
        'finalScore': finalScore,
        'confidenceScore': confidenceScore,
        'matchedByProviders': matchedByProviders,
        'matchedByProviderNames': matchedByProviderNames,
        'matchedClues': matchedClues,
        'matchExplanations': matchExplanations,
        'isExactIdentifierMatch': isExactIdentifierMatch,
        'isSpamDemoted': isSpamDemoted,
        'doi': doi,
        'authorOrCreator': authorOrCreator,
        'publishedDate': publishedDate,
        'extraMetadata': extraMetadata,
      };

  factory FusedResult.fromJson(Map<String, dynamic> json) {
    return FusedResult(
      canonicalUrl: (json['canonicalUrl'] as String?) ?? '',
      displayUrl: (json['displayUrl'] as String?) ?? '',
      domain: (json['domain'] as String?) ?? '',
      title: (json['title'] as String?) ?? '',
      snippet: (json['snippet'] as String?) ?? '',
      thumbnailUrl: json['thumbnailUrl'] as String?,
      category: ResultCategory.values.firstWhere(
        (c) => c.name == json['category'],
        orElse: () => ResultCategory.web,
      ),
      rrfScore: (json['rrfScore'] as num?)?.toDouble() ?? 0.0,
      clueOverlapScore: (json['clueOverlapScore'] as num?)?.toDouble() ?? 0.0,
      finalScore: (json['finalScore'] as num?)?.toDouble() ?? 0.0,
      confidenceScore: (json['confidenceScore'] as num?)?.toDouble() ?? 0.0,
      matchedByProviders:
          List<String>.from(json['matchedByProviders'] as List? ?? const []),
      matchedByProviderNames: List<String>.from(
        json['matchedByProviderNames'] as List? ?? const [],
      ),
      matchedClues:
          List<String>.from(json['matchedClues'] as List? ?? const []),
      matchExplanations:
          List<String>.from(json['matchExplanations'] as List? ?? const []),
      isExactIdentifierMatch:
          (json['isExactIdentifierMatch'] as bool?) ?? false,
      isSpamDemoted: (json['isSpamDemoted'] as bool?) ?? false,
      doi: json['doi'] as String?,
      authorOrCreator: json['authorOrCreator'] as String?,
      publishedDate: json['publishedDate'] as String?,
      extraMetadata: Map<String, dynamic>.from(
        json['extraMetadata'] as Map? ?? const {},
      ),
    );
  }
}
