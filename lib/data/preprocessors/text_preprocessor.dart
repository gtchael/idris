import '../../domain/models/extracted_artifact.dart';
import 'document_preprocessor.dart';

/// Exact Text & Deep OSINT Preprocessor:
/// Detects URLs, DOIs, ISBNs, arXiv IDs, exact quotes, and source code snippets
/// so the orchestrator routes them to archival, academic, book, or code engines.
class TextPreprocessor {
  static final RegExp _urlRegex = RegExp(
    r'https?://[^\s<>"\)\]]+',
    caseSensitive: false,
  );

  static final RegExp _quoteRegex = RegExp(
    r'"([^"]{6,200})"',
  );

  ExtractedArtifact analyzeText(String rawText) {
    final trimmed = rawText.trim();
    if (trimmed.isEmpty) return const ExtractedArtifact();

    final urls = _urlRegex
        .allMatches(trimmed)
        .map((m) => m.group(0)!.trim())
        .toSet()
        .toList();

    final dois = DocumentPreprocessor.extractDois(trimmed);
    final isbns = DocumentPreprocessor.extractIsbns(trimmed);
    final arxivIds = DocumentPreprocessor.extractArxivIds(trimmed);

    final quotes = _quoteRegex
        .allMatches(trimmed)
        .map((m) => m.group(1)!.trim())
        .toSet()
        .toList();

    final isCode = _looksLikeCodeSnippet(trimmed);

    return ExtractedArtifact(
      textOsint: TextOsintMetadata(
        detectedUrls: urls,
        dois: dois,
        isbns: isbns,
        arxivIds: arxivIds,
        exactQuotes: quotes,
        isCodeSnippet: isCode,
      ),
    );
  }

  bool _looksLikeCodeSnippet(String text) {
    int signals = 0;
    const patterns = [
      r'\b(import|export|class|interface|struct|def|fn|func|return|async|await)\b',
      r'\b(const|final|var|let|public|private|static|void)\b',
      r'(=>|::|!=|==|&&|\|\|)',
      r'[\{\};]',
      r'#include\s*<',
    ];
    for (final p in patterns) {
      if (RegExp(p).hasMatch(text)) signals++;
    }
    return signals >= 2;
  }
}
