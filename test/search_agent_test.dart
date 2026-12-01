import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:idris/core/network/dio_client.dart';
import 'package:idris/data/engine/consensus_fusion_engine.dart';
import 'package:idris/data/engine/search_agent_engine.dart';
import 'package:idris/data/preprocessors/description_planner_service.dart';
import 'package:idris/data/providers/keyed/gemini_planner_provider.dart';
import 'package:idris/domain/models/agent_report.dart';
import 'package:idris/domain/models/extracted_artifact.dart';
import 'package:idris/domain/models/fused_result.dart';
import 'package:idris/domain/models/provider_result.dart';
import 'package:idris/domain/models/search_modality.dart';
import 'package:idris/domain/models/search_request.dart';
import 'package:idris/domain/models/search_session.dart';
import 'package:idris/presentation/widgets/agent_verdict_card.dart';

void main() {
  group('DescriptionPlannerService conversational & new intents', () {
    late DescriptionPlannerService planner;

    setUp(() {
      planner = DescriptionPlannerService(GeminiPlannerProvider(DioClient()));
    });

    test('strips conversational wrappers and detects game intent', () {
      final plan = planner.buildOfflineHeuristicPlan(
        "what's that indie game where you're a goose stealing keys from villagers",
      );

      expect(plan.detectedIntent, equals('game'));
      expect(plan.targetSubreddits, contains('tipofmyjoystick'));
      expect(plan.semanticQuery, isNot(contains("what's")));
      expect(plan.interpretedMeaning, isNotNull);
      expect(plan.verificationQueries, isNotEmpty);
    });

    test('detects book intent and routes to r/whatsthatbook', () {
      final plan = planner.buildOfflineHeuristicPlan(
        'trying to find a fantasy novel where the protagonist builds magic bridges',
      );

      expect(plan.detectedIntent, equals('book'));
      expect(plan.targetSubreddits, contains('whatsthatbook'));
    });
  });

  group('SearchAgentEngine offline detective loop', () {
    late SearchAgentEngine agent;
    late DescriptionPlannerService planner;

    setUp(() {
      final gemini = GeminiPlannerProvider(DioClient());
      agent = SearchAgentEngine(gemini);
      planner = DescriptionPlannerService(gemini);
    });

    test('mines candidate leads from Round 1 Reddit Solved & Wikipedia hits', () async {
      const rawQuery = 'indie game where you play as an annoying goose';
      final plan = planner.buildOfflineHeuristicPlan(rawQuery);
      final request = SearchRequest(
        id: 'req-agent-1',
        modality: SearchModality.description,
        depth: SearchDepth.deepDive,
        rawQuery: rawQuery,
        artifact: ExtractedArtifact(searchPlan: plan),
        createdAt: DateTime(2026, 12, 1),
      );

      const round1Results = [
        FusedResult(
          canonicalUrl: 'https://www.reddit.com/r/tipofmyjoystick/comments/abc',
          displayUrl: 'https://www.reddit.com/r/tipofmyjoystick/comments/abc',
          domain: 'reddit.com',
          title: '[r/tipofmyjoystick · Solved] Game where you play as a goose',
          snippet: 'Solved: "Untitled Goose Game" is the indie stealth slapstick game.',
          category: ResultCategory.discussion,
          rrfScore: 0.02,
          clueOverlapScore: 0.6,
          finalScore: 1.0,
          confidenceScore: 70,
          matchedByProviders: ['reddit'],
          matchedByProviderNames: ['Reddit Detective'],
        ),
      ];

      final refinement = await agent.planAdaptiveRound2(
        request: request,
        plan: plan,
        roundOneResults: round1Results,
        geminiApiKey: null,
        geminiEnabled: false,
      );

      expect(refinement, isNotNull);
      expect(refinement!.needsRefinement, isTrue);
      expect(
        refinement.newCandidates.any((c) => c.name == 'Untitled Goose Game'),
        isTrue,
      );
      expect(refinement.pivotedQueries, contains('Untitled Goose Game'));
    });

    test('finalizes report and verifies matching candidates against live hits', () async {
      const rawQuery = 'movie about dreams inside dreams with spinning top';
      final plan = DescriptionSearchPlan(
        detectedIntent: 'movie_tv',
        usedAiPlanner: false,
        plannerEngine: 'Test',
        exactDorkQueries: const ['movie dreams inside dreams'],
        semanticQuery: 'dreams inside dreams spinning top',
        clueTokens: const ['dreams', 'spinning', 'top'],
        interpretedMeaning: 'Looking for a film about nested dreams and a spinning top.',
        candidateNames: const ['Inception'],
        candidates: const [
          AgentCandidateHypothesis(
            name: 'Inception',
            kind: 'Film',
            rationale: 'Christopher Nolan film about nested dream heists',
            confidence: 0.9,
          ),
        ],
      );

      final request = SearchRequest(
        id: 'req-agent-2',
        modality: SearchModality.description,
        depth: SearchDepth.deepDive,
        rawQuery: rawQuery,
        artifact: ExtractedArtifact(searchPlan: plan),
        createdAt: DateTime(2026, 12, 1),
      );

      final initial = agent.createInitialThinkingReport(
        rawQuery: rawQuery,
        willUseGemini: false,
      );
      final planned = agent.applyPlan(
        current: initial,
        plan: plan,
        durationMs: 12,
      );

      const fused = [
        FusedResult(
          canonicalUrl: 'https://en.wikipedia.org/wiki/Inception',
          displayUrl: 'https://en.wikipedia.org/wiki/Inception',
          domain: 'en.wikipedia.org',
          title: 'Inception — Wikipedia',
          snippet: 'Inception is a 2010 science fiction action film about entering dreams.',
          category: ResultCategory.web,
          rrfScore: 0.03,
          clueOverlapScore: 0.7,
          finalScore: 1.5,
          confidenceScore: 88,
          matchedByProviders: ['wikipedia', 'duckduckgo'],
          matchedByProviderNames: ['Wikipedia', 'DuckDuckGo'],
          matchedClues: ['dreams'],
        ),
      ];

      final finalReport = await agent.finalizeReport(
        current: planned,
        request: request,
        plan: plan,
        allCandidates: plan.candidates,
        fusedResults: fused,
        totalRounds: 1,
        geminiApiKey: null,
        geminiEnabled: false,
      );

      expect(finalReport.isThinking, isFalse);
      expect(finalReport.directAnswer, equals('Inception'));
      expect(
        finalReport.primaryVerifiedUrl,
        equals('https://en.wikipedia.org/wiki/Inception'),
      );
      expect(finalReport.candidates.first.verifiedBySearch, isTrue);
      expect(finalReport.traceSteps.length, greaterThanOrEqualTo(3));
    });
  });

  group('ConsensusFusionEngine agent semantic boost & serialization', () {
    test('boosts agent-verified canonical URLs above keyword-only hits', () {
      final fusion = ConsensusFusionEngine();
      final request = SearchRequest(
        id: 'req-boost',
        modality: SearchModality.description,
        depth: SearchDepth.deepDive,
        rawQuery: 'movie where people enter dreams inside dreams',
        artifact: const ExtractedArtifact(
          searchPlan: DescriptionSearchPlan(
            detectedIntent: 'movie_tv',
            usedAiPlanner: true,
            plannerEngine: 'Gemini',
            exactDorkQueries: ['Inception'],
            semanticQuery: 'Inception',
            clueTokens: ['dreams'],
            candidateNames: ['Inception'],
          ),
        ),
        createdAt: DateTime(2026, 12, 1),
      );

      const hits = [
        ProviderResult(
          providerId: 'duckduckgo',
          providerName: 'DuckDuckGo',
          title: 'Top 10 Dreams Inside Dreams Quotes',
          url: 'https://example.com/dreams-quotes',
          snippet: 'People enter dreams inside dreams listicle.',
          category: ResultCategory.web,
          rank: 1,
        ),
        ProviderResult(
          providerId: 'wikipedia',
          providerName: 'Wikipedia',
          title: 'Inception — Wikipedia',
          url: 'https://en.wikipedia.org/wiki/Inception',
          snippet: '2010 sci-fi heist film directed by Christopher Nolan.',
          category: ResultCategory.web,
          rank: 2,
        ),
      ];

      final ranked = fusion.fuseAndRank(
        rawHits: hits,
        request: request,
        agentVerifiedUrls: const ['https://en.wikipedia.org/wiki/Inception'],
      );

      expect(
        ranked.first.canonicalUrl,
        equals('https://en.wikipedia.org/wiki/Inception'),
      );
      expect(
        ranked.first.matchExplanations.any((e) => e.contains('Detective Agent')),
        isTrue,
      );
    });

    test('SearchSession preserves AgentReport across JSON serialization', () {
      final session = SearchSession(
        id: 'sess-1',
        request: SearchRequest(
          id: 'req-1',
          modality: SearchModality.description,
          depth: SearchDepth.deepDive,
          rawQuery: 'yellow room glowing cube',
          createdAt: DateTime(2026, 12, 1),
        ),
        results: const [],
        providerStatuses: const {},
        agentReport: const AgentReport(
          usedAiAgent: true,
          agentEngine: 'Gemini 2.5 Flash Detective Agent',
          understoodIntent: 'Looking for a sci-fi movie with a yellow cube room',
          directAnswer: 'Cube (1997)',
          answerConfidence: 0.91,
          candidates: [
            AgentCandidateHypothesis(
              name: 'Cube',
              kind: 'Film',
              verifiedBySearch: true,
              verifiedUrl: 'https://en.wikipedia.org/wiki/Cube_(1997_film)',
            ),
          ],
          traceSteps: [
            AgentTraceStep(
              stage: 'understanding',
              title: 'Understood intent',
              detail: 'Sci-fi cube room',
            ),
          ],
          followUpSuggestions: ['Cube Zero 2004'],
          totalRounds: 2,
        ),
        isComplete: true,
        createdAt: DateTime(2026, 12, 1),
      );

      final restored = SearchSession.fromJson(session.toJson());
      expect(restored.agentReport, isNotNull);
      expect(restored.agentReport!.directAnswer, equals('Cube (1997)'));
      expect(restored.agentReport!.candidates.first.verifiedBySearch, isTrue);
      expect(restored.agentReport!.totalRounds, equals(2));
      expect(session.toMarkdownReport(), contains('Detective Agent Synthesis'));
    });
  });

  testWidgets('AgentVerdictCard renders verdict, candidates, and expandable trace',
      (WidgetTester tester) async {
    String? tappedFollowUp;
    const report = AgentReport(
      usedAiAgent: true,
      agentEngine: 'Gemini 2.5 Flash Detective Agent',
      understoodIntent: 'Looking for an indie game where you play as a mischievous goose',
      directAnswer: 'Untitled Goose Game (2019)',
      answerExplanation: 'Verified across Wikipedia and Reddit r/tipofmyjoystick.',
      answerConfidence: 0.94,
      candidates: [
        AgentCandidateHypothesis(
          name: 'Untitled Goose Game',
          kind: 'Game',
          verifiedBySearch: true,
        ),
      ],
      traceSteps: [
        AgentTraceStep(
          stage: 'understanding',
          title: 'Understood description',
          detail: 'Mapped stealth-slapstick goose premise',
          queries: ['Untitled Goose Game'],
          durationMs: 240,
        ),
      ],
      followUpSuggestions: ['Untitled Goose Game House House'],
      totalRounds: 1,
      isThinking: false,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: AgentVerdictCard(
              report: report,
              onRunFollowUp: (q) => tappedFollowUp = q,
            ),
          ),
        ),
      ),
    );

    expect(find.text('DETECTIVE AGENT'), findsOneWidget);
    expect(find.text('Untitled Goose Game (2019)'), findsOneWidget);
    expect(find.text('Untitled Goose Game · Game'), findsOneWidget);

    await tester.tap(find.text('Reasoning Trace (1 steps)'));
    await tester.pumpAndSettle();
    expect(find.text('Understood description'), findsOneWidget);

    await tester.tap(find.text('Untitled Goose Game House House'));
    await tester.pump();
    expect(tappedFollowUp, equals('Untitled Goose Game House House'));
  });
}
