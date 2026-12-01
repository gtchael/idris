import 'dart:math' as math;

import '../../core/constants/spam_domains.dart';
import '../../core/utils/text_similarity.dart';
import '../../core/utils/url_canonicalizer.dart';
import '../../domain/models/fused_result.dart';
import '../../domain/models/provider_result.dart';
import '../../domain/models/search_request.dart';

class _MutableCluster {
  String canonicalUrl;
  String displayUrl;
  String domain;
  String title;
  String snippet;
  String? thumbnailUrl;
  ProviderResult bestRankHit;
  double rrfScore = 0.0;
  double maxProviderConfidence = 0.0;
  bool exactIdMatch = false;
  String? doi;
  String? authorOrCreator;
  String? publishedDate;
  final Set<String> providerIds = {};
  final List<String> providerNames = [];
  final Map<String, int> providerRanks = {};
  final Map<String, dynamic> extraMetadata = {};

  _MutableCluster({
    required this.canonicalUrl,
    required this.displayUrl,
    required this.domain,
    required this.title,
    required this.snippet,
    this.thumbnailUrl,
    required this.bestRankHit,
    this.doi,
    this.authorOrCreator,
    this.publishedDate,
  });
}

/// Reciprocal Rank Fusion (RRF) + Cross-Engine Consensus Boost + Local BM25 /
/// Jaccard Clue-Verification Reranker.
class ConsensusFusionEngine {
  static const int rrfK = 60;

  List<FusedResult> fuseAndRank({
    required List<ProviderResult> rawHits,
    required SearchRequest request,
    Map<String, double> providerWeights = const {},
    List<String> agentVerifiedUrls = const [],
  }) {
    if (rawHits.isEmpty) return const [];

    final clustersByKey = <String, _MutableCluster>{};
    final doiToKey = <String, String>{};

    final knownDois = <String>{
      ...?request.artifact.documentMetadata?.dois.map((d) => d.toLowerCase()),
      ...?request.artifact.textOsint?.dois.map((d) => d.toLowerCase()),
    };

    for (final hit in rawHits) {
      final canonical = UrlCanonicalizer.canonicalize(hit.url);
      if (canonical.isEmpty) continue;

      final cleanDoi = hit.doi
          ?.trim()
          .toLowerCase()
          .replaceFirst('https://doi.org/', '');

      String clusterKey = canonical;
      if (cleanDoi != null && cleanDoi.isNotEmpty) {
        if (doiToKey.containsKey(cleanDoi)) {
          clusterKey = doiToKey[cleanDoi]!;
        } else {
          doiToKey[cleanDoi] = clusterKey;
        }
      }

      final domain = UrlCanonicalizer.extractDomain(canonical);
      final weight = providerWeights[hit.providerId] ?? 1.0;
      final safeRank = math.max(1, hit.rank);
      final rrfContribution = weight / (rrfK + safeRank);

      final existing = clustersByKey[clusterKey];
      if (existing == null) {
        final cluster = _MutableCluster(
          canonicalUrl: canonical,
          displayUrl: hit.url,
          domain: domain,
          title: hit.title,
          snippet: hit.snippet,
          thumbnailUrl: hit.thumbnailUrl,
          bestRankHit: hit,
          doi: hit.doi,
          authorOrCreator: hit.authorOrCreator,
          publishedDate: hit.publishedDate,
        );
        cluster.rrfScore = rrfContribution;
        cluster.providerIds.add(hit.providerId);
        cluster.providerNames.add(hit.providerName);
        cluster.providerRanks[hit.providerName] = safeRank;
        cluster.extraMetadata.addAll(hit.extraMetadata);
        if (hit.providerConfidence != null) {
          cluster.maxProviderConfidence = hit.providerConfidence!;
          if (hit.providerConfidence! >= 0.92) {
            cluster.exactIdMatch = true;
          }
        }
        if (cleanDoi != null && knownDois.contains(cleanDoi)) {
          cluster.exactIdMatch = true;
        }
        clustersByKey[clusterKey] = cluster;
      } else {
        // Only add RRF once per independent provider (keep best rank from same provider)
        final prevRank = existing.providerRanks[hit.providerName];
        if (!existing.providerIds.contains(hit.providerId)) {
          existing.providerIds.add(hit.providerId);
          existing.providerNames.add(hit.providerName);
          existing.providerRanks[hit.providerName] = safeRank;
          existing.rrfScore += rrfContribution;
        } else if (prevRank != null && safeRank < prevRank) {
          final prevContribution = weight / (rrfK + prevRank);
          existing.rrfScore =
              (existing.rrfScore - prevContribution) + rrfContribution;
          existing.providerRanks[hit.providerName] = safeRank;
        }

        if (hit.snippet.length > existing.snippet.length) {
          existing.snippet = hit.snippet;
        }
        if (existing.thumbnailUrl == null && hit.thumbnailUrl != null) {
          existing.thumbnailUrl = hit.thumbnailUrl;
        }
        existing.doi ??= hit.doi;
        existing.authorOrCreator ??= hit.authorOrCreator;
        existing.publishedDate ??= hit.publishedDate;
        existing.extraMetadata.addAll(hit.extraMetadata);

        if (hit.providerConfidence != null &&
            hit.providerConfidence! > existing.maxProviderConfidence) {
          existing.maxProviderConfidence = hit.providerConfidence!;
          if (hit.providerConfidence! >= 0.92) {
            existing.exactIdMatch = true;
          }
        }
        if (cleanDoi != null && knownDois.contains(cleanDoi)) {
          existing.exactIdMatch = true;
        }
      }
    }

    final clusters = clustersByKey.values.toList();

    // Prepare Clue-Verification corpus for BM25 + Jaccard overlap
    final cluePool = <String>{
      ...?request.artifact.searchPlan?.clueTokens,
      ...TextSimilarity.tokenize(request.rawQuery),
      if (request.artifact.ocrText != null)
        ...TextSimilarity.tokenize(request.artifact.ocrText!).take(10),
      if (request.artifact.documentMetadata?.title != null)
        ...TextSimilarity.tokenize(request.artifact.documentMetadata!.title!),
    }.where((t) => t.trim().length >= 2).toList();

    final candidateTexts =
        clusters.map((c) => '${c.title} ${c.snippet}').toList();
    final bm25Scores = TextSimilarity.computeBm25Batch(
      queryTokens: cluePool,
      documents: candidateTexts,
    );

    final candidateNames = (request.artifact.searchPlan?.candidateNames ?? const [])
        .map((n) => n.trim().toLowerCase())
        .where((n) => n.length >= 2)
        .toList();

    final verifiedRankByUrl = <String, int>{};
    for (int idx = 0; idx < agentVerifiedUrls.length; idx++) {
      verifiedRankByUrl[agentVerifiedUrls[idx]] = idx;
    }

    final fused = <FusedResult>[];
    for (int i = 0; i < clusters.length; i++) {
      final c = clusters[i];
      final candidateText = candidateTexts[i];
      final lowerTitle = c.title.toLowerCase();
      final bm25 = bm25Scores[i];
      final jaccard = cluePool.isEmpty
          ? 0.0
          : TextSimilarity.jaccardSimilarity(
              cluePool,
              TextSimilarity.tokenize(candidateText),
            );
      final clueOverlap = (0.65 * bm25 + 0.35 * jaccard).clamp(0.0, 1.0);
      final matchedClues = TextSimilarity.matchedClues(
        clueTokens: cluePool,
        candidateText: candidateText,
      );

      final matchesAgentCandidate = candidateNames.any(
        (cand) => lowerTitle.contains(cand),
      );
      final agentVerifiedIdx = verifiedRankByUrl[c.canonicalUrl];
      final isAgentVerified = agentVerifiedIdx != null;

      final consensusCount = c.providerIds.length;
      final consensusMultiplier =
          consensusCount > 1 ? (1.0 + 0.35 * (consensusCount - 1)) : 1.0;

      // Normalize RRF baseline (~0.016 per top-1 hit) onto ~0..1 scale
      final scaledRrf = (c.rrfScore * 38.0).clamp(0.0, 2.5);
      final agentBoost = isAgentVerified
          ? (0.95 - (agentVerifiedIdx * 0.12)).clamp(0.35, 0.95)
          : (matchesAgentCandidate ? 0.32 : 0.0);

      double combinedScore = scaledRrf * consensusMultiplier +
          (clueOverlap * 0.45) +
          (c.maxProviderConfidence * 0.55) +
          (c.exactIdMatch ? 0.65 : 0.0) +
          agentBoost;

      final isSpam = SpamDomains.isSpamOrMirrorDomain(c.domain);
      if (isSpam) {
        combinedScore *= 0.25;
      }

      // Compute calibrated human-readable confidence percentage (15% .. 99%)
      double confidence = 32.0 +
          (scaledRrf * 28.0) +
          ((consensusCount - 1) * 14.0) +
          (clueOverlap * 22.0) +
          (c.maxProviderConfidence * 30.0) +
          (c.exactIdMatch ? 18.0 : 0.0) +
          (isAgentVerified ? 18.0 : (matchesAgentCandidate ? 8.0 : 0.0));
      if (isSpam) confidence *= 0.45;
      confidence = confidence.clamp(12.0, 99.0);

      final explanations = <String>[
        if (isAgentVerified)
          'Verified by Idris Detective Agent (#${agentVerifiedIdx + 1} semantic match to your description).',
        if (!isAgentVerified && matchesAgentCandidate)
          'Matches a candidate title hypothesized by the Search Agent.',
        if (consensusCount > 1)
          'Cross-verified independently by $consensusCount engines (${c.providerNames.join(', ')}).',
        if (consensusCount == 1)
          'Surfaced by ${c.providerNames.first} at rank #${c.providerRanks.values.first} (RRF ${c.rrfScore.toStringAsFixed(4)}).',
        if (c.exactIdMatch)
          'Exact cryptographic/identifier or high-similarity visual/audio match verified.',
        if (c.maxProviderConfidence > 0)
          'Direct engine similarity score: ${(c.maxProviderConfidence * 100).toStringAsFixed(1)}%.',
        if (matchedClues.isNotEmpty)
          'Matched ${matchedClues.length} description/artifact clues: ${matchedClues.take(8).join(', ')}.',
        if (isSpam)
          'Demoted automatically: ${c.domain} is flagged as a low-signal mirror/aggregator domain.',
      ];

      fused.add(
        FusedResult(
          canonicalUrl: c.canonicalUrl,
          displayUrl: c.displayUrl,
          domain: c.domain,
          title: c.title,
          snippet: c.snippet,
          thumbnailUrl: c.thumbnailUrl,
          category: c.bestRankHit.category,
          rrfScore: c.rrfScore,
          clueOverlapScore: clueOverlap,
          finalScore: combinedScore,
          confidenceScore: confidence,
          matchedByProviders: c.providerIds.toList(),
          matchedByProviderNames: c.providerNames,
          matchedClues: matchedClues,
          matchExplanations: explanations,
          isExactIdentifierMatch: c.exactIdMatch,
          isSpamDemoted: isSpam,
          doi: c.doi,
          authorOrCreator: c.authorOrCreator,
          publishedDate: c.publishedDate,
          extraMetadata: c.extraMetadata,
        ),
      );
    }

    fused.sort((a, b) => b.finalScore.compareTo(a.finalScore));
    return fused;
  }
}
