import 'package:flutter_test/flutter_test.dart';
import 'package:idris/data/engine/consensus_fusion_engine.dart';
import 'package:idris/domain/models/extracted_artifact.dart';
import 'package:idris/domain/models/provider_result.dart';
import 'package:idris/domain/models/search_modality.dart';
import 'package:idris/domain/models/search_request.dart';

void main() {
  group('ConsensusFusionEngine', () {
    final engine = ConsensusFusionEngine();

    test('ranks multi-engine consensus matches above single-engine hits and demotes spam', () {
      final request = SearchRequest(
        id: 'req-1',
        modality: SearchModality.description,
        depth: SearchDepth.deepDive,
        rawQuery: 'early sci-fi movie yellow room glowing cube',
        artifact: const ExtractedArtifact(
          searchPlan: DescriptionSearchPlan(
            detectedIntent: 'movie_tv',
            usedAiPlanner: false,
            plannerEngine: 'Test',
            exactDorkQueries: ['movie yellow room cube'],
            semanticQuery: 'sci-fi movie yellow room cube',
            clueTokens: ['yellow', 'cube', 'room'],
          ),
        ),
        createdAt: DateTime(2026, 11, 27),
      );

      final hits = <ProviderResult>[
        //Spam/mirror domain at rank 1 on a single engine
        const ProviderResult(
          providerId: 'duckduckgo',
          providerName: 'DuckDuckGo',
          title: 'Yellow cube aesthetic pin',
          url: 'https://www.pinterest.com/pin/123456/',
          snippet: 'Yellow cube room pin',
          category: ResultCategory.visualMedia,
          rank: 1,
        ),
        // Canonical primary hit returned by THREE independent providers
        const ProviderResult(
          providerId: 'wikipedia',
          providerName: 'Wikipedia',
          title: 'Cube (1997 film) — Wikipedia',
          url: 'https://en.wikipedia.org/wiki/Cube_(1997_film)?utm_source=ddg',
          snippet:
              'Strangers wake up inside a giant glowing yellow and amber cube-shaped room.',
          category: ResultCategory.web,
          rank: 2,
        ),
        const ProviderResult(
          providerId: 'reddit',
          providerName: 'Reddit Detective',
          title: '[r/tipofmytongue · Solved!] Movie where guy wakes in yellow cube room',
          url: 'http://m.en.wikipedia.org/wiki/Cube_(1997_film)#Plot',
          snippet: 'Solved: Cube (1997) features yellow rooms in a glowing cube maze.',
          category: ResultCategory.discussion,
          rank: 1,
        ),
        const ProviderResult(
          providerId: 'hacker_news',
          providerName: 'Hacker News',
          title: 'Retrospective: Cube (1997)',
          url: 'https://en.wikipedia.org/wiki/Cube_(1997_film)/',
          snippet: 'Classic sci-fi thriller set in cubic rooms.',
          category: ResultCategory.discussion,
          rank: 3,
        ),
      ];

      final ranked = engine.fuseAndRank(rawHits: hits, request: request);

      expect(ranked.length, equals(2));
      expect(
        ranked.first.canonicalUrl,
        equals('https://en.wikipedia.org/wiki/Cube_(1997_film)'),
      );
      expect(ranked.first.consensusCount, equals(3));
      expect(ranked.first.matchedClues, containsAll(['yellow', 'cube', 'room']));
      expect(ranked.last.isSpamDemoted, isTrue);
      expect(ranked.first.finalScore, greaterThan(ranked.last.finalScore));
    });

    test('merges scholarly hits across different URLs when canonical DOI matches', () {
      final request = SearchRequest(
        id: 'req-doi',
        modality: SearchModality.pdf,
        depth: SearchDepth.deepDive,
        rawQuery: '10.1038/nature14539',
        createdAt: DateTime(2026, 11, 27),
      );

      const hits = [
        ProviderResult(
          providerId: 'openalex',
          providerName: 'OpenAlex',
          title: 'Deep learning',
          url: 'https://www.nature.com/articles/nature14539.pdf',
          snippet: 'LeCun, Bengio, Hinton (2015)',
          category: ResultCategory.pdfPaper,
          rank: 1,
          doi: '10.1038/nature14539',
        ),
        ProviderResult(
          providerId: 'crossref',
          providerName: 'Crossref',
          title: 'Deep learning',
          url: 'https://doi.org/10.1038/nature14539',
          snippet: 'Nature · DOI: 10.1038/nature14539',
          category: ResultCategory.pdfPaper,
          rank: 1,
          doi: 'https://doi.org/10.1038/NATURE14539',
        ),
      ];

      final ranked = engine.fuseAndRank(rawHits: hits, request: request);
      expect(ranked.length, equals(1));
      expect(ranked.first.consensusCount, equals(2));
      expect(
        ranked.first.matchedByProviderNames,
        containsAll(['OpenAlex', 'Crossref']),
      );
    });
  });
}
