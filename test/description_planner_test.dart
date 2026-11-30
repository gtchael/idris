import 'package:flutter_test/flutter_test.dart';
import 'package:idris/core/network/dio_client.dart';
import 'package:idris/data/preprocessors/description_planner_service.dart';
import 'package:idris/data/providers/keyed/gemini_planner_provider.dart';

void main() {
  group('DescriptionPlannerService (Offline Keyless Heuristic Engine)', () {
    late DescriptionPlannerService planner;

    setUp(() {
      final client = DioClient();
      planner = DescriptionPlannerService(GeminiPlannerProvider(client));
    });

    test('detects movie_tv intent, extracts decade years, and builds Reddit TOMT dork', () {
      final plan = planner.buildOfflineHeuristicPlan(
        'an early 2010s sci-fi movie where a guy wakes up in a yellow room with a glowing cube',
      );

      expect(plan.usedAiPlanner, isFalse);
      expect(plan.detectedIntent, equals('movie_tv'));
      expect(plan.extractedYears, contains('2010'));
      expect(plan.clueTokens, containsAll(['yellow', 'room', 'glowing', 'cube']));
      expect(plan.targetSubreddits, contains('tipofmytongue'));
      expect(
        plan.exactDorkQueries.any((q) => q.contains('tipofmytongue')),
        isTrue,
      );
    });

    test('detects paper_pdf intent and generates filetype:pdf precision query', () {
      final plan = planner.buildOfflineHeuristicPlan(
        'that MIT research PDF about algae-powered solar windows',
      );

      expect(plan.detectedIntent, equals('paper_pdf'));
      expect(
        plan.exactDorkQueries.any((q) => q.startsWith('filetype:pdf')),
        isTrue,
      );
      expect(plan.clueTokens, contains('MIT'));
    });

    test('detects music_audio intent and routes to r/NameThatSong', () {
      final plan = planner.buildOfflineHeuristicPlan(
        'a synth-pop song whose music video has neon roller skaters',
      );

      expect(plan.detectedIntent, equals('music_audio'));
      expect(plan.targetSubreddits, contains('NameThatSong'));
    });
  });
}
