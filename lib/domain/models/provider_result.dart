import 'search_modality.dart';

/// Normalized hit returned by an individual [SearchProvider] adapter.
class ProviderResult {
  final String providerId;
  final String providerName;
  final String title;
  final String url;
  final String snippet;
  final String? thumbnailUrl;
  final String? mediaUrl;
  final ResultCategory category;
  final int rank; // 1-based rank inside this provider's response
  final double? providerConfidence; // 0.0..1.0 when provider reports similarity
  final String? doi;
  final String? authorOrCreator;
  final String? publishedDate;
  final Map<String, dynamic> extraMetadata;

  const ProviderResult({
    required this.providerId,
    required this.providerName,
    required this.title,
    required this.url,
    required this.snippet,
    this.thumbnailUrl,
    this.mediaUrl,
    required this.category,
    required this.rank,
    this.providerConfidence,
    this.doi,
    this.authorOrCreator,
    this.publishedDate,
    this.extraMetadata = const {},
  });

  Map<String, dynamic> toJson() => {
        'providerId': providerId,
        'providerName': providerName,
        'title': title,
        'url': url,
        'snippet': snippet,
        'thumbnailUrl': thumbnailUrl,
        'mediaUrl': mediaUrl,
        'category': category.name,
        'rank': rank,
        'providerConfidence': providerConfidence,
        'doi': doi,
        'authorOrCreator': authorOrCreator,
        'publishedDate': publishedDate,
        'extraMetadata': extraMetadata,
      };
}
