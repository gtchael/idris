import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:idris/core/utils/cross_modal_conflict.dart';
import 'package:idris/domain/models/agent_report.dart';
import 'package:idris/domain/models/extracted_artifact.dart';
import 'package:idris/domain/models/search_modality.dart';
import 'package:idris/presentation/widgets/agent_verdict_card.dart';

void main() {
  group('Stale state reset & file modality inference', () {
    test('resetDerivedAnalysis clears previous searchPlan and textOsint', () {
      final artifact = ExtractedArtifact(
        fileName: 'scene.jpg',
        primaryBytes: Uint8List.fromList([1, 2, 3]),
        searchPlan: const DescriptionSearchPlan(
          detectedIntent: 'movie_tv',
          usedAiPlanner: true,
          plannerEngine: 'Gemini',
          exactDorkQueries: ['old query'],
          semanticQuery: 'old query',
          clueTokens: ['old'],
        ),
        textOsint: const TextOsintMetadata(dois: ['10.1000/old']),
        relayedImageUrl: 'https://uguu.se/scene.jpg',
      );

      final reset = artifact.resetDerivedAnalysis();
      expect(reset.searchPlan, isNull);
      expect(reset.textOsint, isNull);
      expect(reset.primaryBytes, isNotNull);
      expect(reset.relayedImageUrl, 'https://uguu.se/scene.jpg');
      expect(reset.inferredFileModality, SearchModality.image);
    });

    test('inferredFileModality distinguishes image, video, audio, pdf, and document', () {
      expect(
        ExtractedArtifact(
          fileName: 'song.mp3',
          audioMetadata: const AudioClipMetadata(format: 'mp3'),
        ).inferredFileModality,
        SearchModality.audio,
      );
      expect(
        ExtractedArtifact(
          fileName: 'clip.mp4',
          keyframes: [
            VideoKeyframe(
              index: 0,
              timestampMs: 0,
              bytes: Uint8List.fromList([1, 2]),
            ),
          ],
        ).inferredFileModality,
        SearchModality.video,
      );
      expect(
        const ExtractedArtifact(
          fileName: 'paper.pdf',
          documentMetadata: DocumentMetadata(title: 'Solar Windows'),
        ).inferredFileModality,
        SearchModality.pdf,
      );
      expect(
        const ExtractedArtifact(
          fileName: 'notes.docx',
          documentMetadata: DocumentMetadata(title: 'Project Notes'),
        ).inferredFileModality,
        SearchModality.document,
      );
    });
  });

  group('CrossModalConflictAnalyzer', () {
    test('flags PDF attached with unrelated movie prompt', () {
      const pdfArtifact = ExtractedArtifact(
        fileName: 'mit_solar_windows.pdf',
        documentMetadata: DocumentMetadata(
          title: 'Transparent Luminescent Solar Concentrators for Windows',
          extractedTextSample:
              'Photovoltaic energy harvesting using transparent glass windows developed at MIT.',
        ),
      );

      final conflict = CrossModalConflictAnalyzer.analyzePreSearch(
        artifact: pdfArtifact,
        rawQuery: '1999 sci-fi movie with Keanu Reeves and red pill',
      );
      expect(conflict.hasConflict, isTrue);
      expect(conflict.fileSummary, contains('Transparent Luminescent Solar'));
    });

    test('does NOT flag PDF with aligned prompt or generic helper prompt', () {
      const pdfArtifact = ExtractedArtifact(
        fileName: 'mit_solar_windows.pdf',
        documentMetadata: DocumentMetadata(
          title: 'Transparent Luminescent Solar Concentrators for Windows',
          extractedTextSample:
              'Photovoltaic energy harvesting using transparent glass windows developed at MIT.',
        ),
      );

      expect(
        CrossModalConflictAnalyzer.analyzePreSearch(
          artifact: pdfArtifact,
          rawQuery: 'MIT transparent solar windows paper',
        ).hasConflict,
        isFalse,
      );
      expect(
        CrossModalConflictAnalyzer.analyzePreSearch(
          artifact: pdfArtifact,
          rawQuery: 'find the original source of this paper',
        ).hasConflict,
        isFalse,
      );
    });

    test('flags MP3 audio attached with PDF/document prompt or different song', () {
      final audioArtifact = ExtractedArtifact(
        fileName: 'blinding_lights_the_weeknd.mp3',
        audioMetadata: AudioClipMetadata(
          format: 'mp3',
          bytes: Uint8List.fromList([0, 1, 2]),
        ),
      );

      final docMismatch = CrossModalConflictAnalyzer.analyzePreSearch(
        artifact: audioArtifact,
        rawQuery: 'find the research paper PDF with DOI 10.1038/nature14539',
      );
      expect(docMismatch.hasConflict, isTrue);

      final topicMismatch = CrossModalConflictAnalyzer.analyzePreSearch(
        artifact: audioArtifact,
        rawQuery: 'Bohemian Rhapsody Queen rock opera',
      );
      expect(topicMismatch.hasConflict, isTrue);

      final genericMusicQ = CrossModalConflictAnalyzer.analyzePreSearch(
        artifact: audioArtifact,
        rawQuery: 'what song is this?',
      );
      expect(genericMusicQ.hasConflict, isFalse);
    });

    test('flags post-identification mismatch for Image/Video vs typed prompt', () {
      final mismatch =
          CrossModalConflictAnalyzer.analyzeIdentifiedSubjectAgainstText(
        fileModality: SearchModality.image,
        identifiedFileSubject: 'The Hunger Games (2012)',
        fileEvidenceLabels: ['Katniss Everdeen', 'Jennifer Lawrence', 'Effie Trinket'],
        rawQuery: 'Inception 2010 spinning top dream heist',
      );
      expect(mismatch.hasConflict, isTrue);
      expect(mismatch.reason, contains('The Hunger Games'));

      final aligned =
          CrossModalConflictAnalyzer.analyzeIdentifiedSubjectAgainstText(
        fileModality: SearchModality.image,
        identifiedFileSubject: 'The Hunger Games (2012)',
        fileEvidenceLabels: ['Katniss Everdeen', 'Jennifer Lawrence'],
        rawQuery: 'Jennifer Lawrence Hunger Games reaping scene',
      );
      expect(aligned.hasConflict, isFalse);

      final helperOnly =
          CrossModalConflictAnalyzer.analyzeIdentifiedSubjectAgainstText(
        fileModality: SearchModality.video,
        identifiedFileSubject: 'The Hunger Games (2012)',
        fileEvidenceLabels: ['Katniss Everdeen'],
        rawQuery: 'what movie is this clip from?',
      );
      expect(helperOnly.hasConflict, isFalse);
    });
  });

  testWidgets('AgentVerdictCard renders conflict banner and triggers resolver callbacks',
      (WidgetTester tester) async {
    bool fileOnlyTapped = false;
    bool textOnlyTapped = false;

    const report = AgentReport(
      usedAiAgent: true,
      agentEngine: 'Gemini 2.5 Flash Visual Detective',
      understoodIntent: 'Scene from The Hunger Games (2012)',
      directAnswer: 'The Hunger Games (2012) · Film',
      answerConfidence: 0.96,
      hasInputConflict: true,
      conflictSummary:
          'The attached image depicts The Hunger Games (2012), which differs from your typed prompt about Inception.',
      fileEntitySummary: 'Image: The Hunger Games (2012)',
      textQuerySummary: 'Inception 2010 spinning top',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: AgentVerdictCard(
              report: report,
              onSearchFileOnly: () => fileOnlyTapped = true,
              onSearchTextOnly: () => textOnlyTapped = true,
            ),
          ),
        ),
      ),
    );

    expect(find.text('INPUT MISMATCH: FILE VS. TEXT PROMPT'), findsOneWidget);
    expect(find.text('Search File Only'), findsOneWidget);
    expect(find.text('Search Text Only'), findsOneWidget);

    await tester.tap(find.text('Search File Only'));
    await tester.pump();
    expect(fileOnlyTapped, isTrue);

    await tester.tap(find.text('Search Text Only'));
    await tester.pump();
    expect(textOnlyTapped, isTrue);
  });
}
