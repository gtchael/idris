import 'dart:math' as math;

/// Local BM25 / TF-IDF & Jaccard clue-overlap scorer used by the
/// Clue-Verification Reranker to evaluate candidate hits against user descriptions.
abstract final class TextSimilarity {
  static const Set<String> stopWords = {
    'a',
    'about',
    'above',
    'after',
    'again',
    'against',
    'all',
    'am',
    'an',
    'and',
    'any',
    'are',
    'as',
    'at',
    'be',
    'because',
    'been',
    'before',
    'being',
    'below',
    'between',
    'both',
    'but',
    'by',
    'can',
    'could',
    'did',
    'do',
    'does',
    'doing',
    'down',
    'during',
    'each',
    'early',
    'few',
    'find',
    'for',
    'from',
    'further',
    'get',
    'got',
    'guy',
    'had',
    'has',
    'have',
    'having',
    'he',
    'help',
    'her',
    'here',
    'hers',
    'herself',
    'him',
    'himself',
    'his',
    'how',
    'i',
    'if',
    'in',
    'into',
    'is',
    'it',
    'its',
    'itself',
    'just',
    'late',
    'like',
    'looking',
    'me',
    'might',
    'more',
    'most',
    'my',
    'myself',
    'no',
    'nor',
    'not',
    'now',
    'of',
    'off',
    'on',
    'once',
    'one',
    'only',
    'or',
    'other',
    'our',
    'ours',
    'out',
    'over',
    'own',
    'remember',
    'same',
    'saw',
    'she',
    'should',
    'so',
    'some',
    'somebody',
    'someone',
    'something',
    'such',
    'than',
    'that',
    'the',
    'their',
    'theirs',
    'them',
    'themselves',
    'then',
    'there',
    'these',
    'they',
    'thing',
    'think',
    'this',
    'those',
    'through',
    'to',
    'too',
    'trying',
    'under',
    'until',
    'up',
    'very',
    'was',
    'we',
    'were',
    'what',
    'when',
    'where',
    'which',
    'while',
    'who',
    'whom',
    'whose',
    'why',
    'with',
    'would',
    'you',
    'your',
  };

  /// Extracts normalized lowercase alphanumeric tokens, dropping stopwords.
  static List<String> tokenize(String text, {bool removeStopWords = true}) {
    if (text.trim().isEmpty) return const [];
    final raw = text
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\.\-\/]+'), ' ')
        .split(RegExp(r'\s+'))
        .map((t) => t.replaceAll(RegExp(r'^[\.\-\/]+|[\.\-\/]+$'), ''))
        .where((t) => t.length >= 2)
        .toList();
    if (!removeStopWords) return raw;
    return raw.where((t) => !stopWords.contains(t)).toList();
  }

  /// Computes Jaccard token overlap in [0.0, 1.0].
  static double jaccardSimilarity(Iterable<String> a, Iterable<String> b) {
    final setA = a.map((e) => e.toLowerCase()).toSet();
    final setB = b.map((e) => e.toLowerCase()).toSet();
    if (setA.isEmpty || setB.isEmpty) return 0.0;
    final intersection = setA.intersection(setB).length;
    final union = setA.union(setB).length;
    return union == 0 ? 0.0 : intersection / union;
  }

  /// Computes BM25 scores for a corpus of documents against [queryTokens].
  /// Returns normalized BM25 scores in [0.0, 1.0] aligned with [documents].
  static List<double> computeBm25Batch({
    required List<String> queryTokens,
    required List<String> documents,
    double k1 = 1.5,
    double b = 0.75,
  }) {
    if (documents.isEmpty) return const [];
    final uniqueQuery = queryTokens.map((t) => t.toLowerCase()).toSet().toList();
    if (uniqueQuery.isEmpty) {
      return List<double>.filled(documents.length, 0.0);
    }

    final tokenizedDocs =
        documents.map((d) => tokenize(d, removeStopWords: true)).toList();
    final totalDocs = tokenizedDocs.length;
    final avgDocLen = tokenizedDocs.fold<int>(0, (s, d) => s + d.length) /
        math.max(1, totalDocs);

    // Document frequency per query term
    final docFreq = <String, int>{};
    for (final term in uniqueQuery) {
      int df = 0;
      for (final doc in tokenizedDocs) {
        if (doc.contains(term)) df++;
      }
      docFreq[term] = df;
    }

    final rawScores = List<double>.filled(totalDocs, 0.0);
    double maxScore = 0.0;

    for (int i = 0; i < totalDocs; i++) {
      final doc = tokenizedDocs[i];
      if (doc.isEmpty) continue;

      final tfMap = <String, int>{};
      for (final token in doc) {
        tfMap[token] = (tfMap[token] ?? 0) + 1;
      }

      double score = 0.0;
      for (final term in uniqueQuery) {
        final tf = tfMap[term] ?? 0;
        if (tf == 0) continue;
        final df = docFreq[term] ?? 0;
        final idf = math.log(1.0 + (totalDocs - df + 0.5) / (df + 0.5));
        final normDenom =
            tf + k1 * (1.0 - b + b * (doc.length / math.max(1.0, avgDocLen)));
        score += idf * ((tf * (k1 + 1.0)) / normDenom);
      }

      rawScores[i] = score;
      if (score > maxScore) {
        maxScore = score;
      }
    }

    if (maxScore <= 0.0) return rawScores;
    return rawScores.map((s) => (s / maxScore).clamp(0.0, 1.0)).toList();
  }

  /// Finds which specific clue tokens or multi-word phrases appear in [candidateText].
  static List<String> matchedClues({
    required List<String> clueTokens,
    required String candidateText,
  }) {
    if (clueTokens.isEmpty || candidateText.trim().isEmpty) return const [];
    final lowerCandidate = candidateText.toLowerCase();
    final candidateTokenSet = tokenize(candidateText, removeStopWords: false).toSet();

    final matched = <String>[];
    for (final clue in clueTokens) {
      final clean = clue.trim();
      if (clean.isEmpty) continue;
      final lowerClue = clean.toLowerCase();
      if (lowerClue.contains(' ')) {
        if (lowerCandidate.contains(lowerClue)) {
          matched.add(clean);
        }
      } else if (candidateTokenSet.contains(lowerClue) ||
          (lowerClue.length >= 4 && lowerCandidate.contains(lowerClue))) {
        matched.add(clean);
      }
    }
    return matched.toSet().toList();
  }
}
