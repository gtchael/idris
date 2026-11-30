import 'package:dio/dio.dart';

import '../../core/utils/text_similarity.dart';
import '../../domain/models/extracted_artifact.dart';
import '../providers/keyed/gemini_planner_provider.dart';

/// "Describe-to-Find" Natural Language Detective Planner.
/// Uses Gemini AI Studio when a free key is configured, and ALWAYS falls back
/// to a pure-Dart zero-config Heuristic NLP Query Deconstructor offline.
class DescriptionPlannerService {
  final GeminiPlannerProvider _geminiPlanner;

  DescriptionPlannerService(this._geminiPlanner);

  static const Map<String, Set<String>> _intentKeywords = {
    'movie_tv': {
      'movie',
      'film',
      'series',
      'episode',
      'show',
      'actor',
      'actress',
      'scene',
      'sci-fi',
      'scifi',
      'thriller',
      'horror',
      'character',
      'plot',
      'ending',
      'wakes',
      'cinema',
      'tv',
      'netflix',
      'director',
      'trailer',
    },
    'music_audio': {
      'song',
      'music',
      'track',
      'album',
      'band',
      'singer',
      'vocalist',
      'lyrics',
      'melody',
      'chorus',
      'synth',
      'synth-pop',
      'synthpop',
      'rap',
      'rock',
      'indie',
      'electronic',
      'beat',
      'guitar',
      'piano',
      'riff',
      'mv',
    },
    'paper_pdf': {
      'pdf',
      'paper',
      'study',
      'research',
      'journal',
      'thesis',
      'dissertation',
      'whitepaper',
      'preprint',
      'arxiv',
      'doi',
      'mit',
      'stanford',
      'ieee',
      'acm',
      'nature',
      'university',
      'citation',
      'authors',
      'algorithm',
    },
    'anime_art': {
      'anime',
      'manga',
      'ova',
      'webtoon',
      'manhwa',
      'shonen',
      'isekai',
      'mecha',
      'studio',
      'ghibli',
      'pixiv',
      'illustration',
      'fanart',
      'artwork',
      'chibi',
      'waifu',
      'sensei',
    },
    'code_repo': {
      'github',
      'repo',
      'repository',
      'library',
      'package',
      'cli',
      'framework',
      'open-source',
      'opensource',
      'rust',
      'python',
      'flutter',
      'dart',
      'typescript',
      'javascript',
      'terminal',
      'plugin',
      'sdk',
    },
    'visual_meme': {
      'meme',
      'gif',
      'template',
      'comic',
      'webcomic',
      'panel',
      'reaction',
      'viral',
      'screenshot',
      'tweet',
      'poster',
    },
    'product': {
      'product',
      'gadget',
      'tool',
      'device',
      'brand',
      'chair',
      'lamp',
      'watch',
      'shoes',
      'jacket',
      'bottle',
      'toy',
      'vintage',
      'object',
      'kitchen',
      'hardware',
    },
  };

  /// Deconstructs [rawDescription] into multi-angle queries and clue tokens.
  Future<DescriptionSearchPlan> buildPlan(
    String rawDescription, {
    String? geminiApiKey,
    bool geminiEnabled = true,
    CancelToken? cancelToken,
  }) async {
    final clean = rawDescription.trim();
    if (clean.isEmpty) {
      return const DescriptionSearchPlan(
        detectedIntent: 'general_memory',
        usedAiPlanner: false,
        plannerEngine: 'Offline Heuristic NLP',
        exactDorkQueries: [],
        semanticQuery: '',
        clueTokens: [],
      );
    }

    if (geminiEnabled &&
        geminiApiKey != null &&
        geminiApiKey.trim().isNotEmpty) {
      final aiPlan = await _geminiPlanner.generateSearchPlan(
        clean,
        apiKey: geminiApiKey,
        cancelToken: cancelToken,
      );
      if (aiPlan != null && aiPlan.exactDorkQueries.isNotEmpty) {
        return aiPlan;
      }
    }

    return buildOfflineHeuristicPlan(clean);
  }

  /// Zero-config pure-Dart NLP query deconstructor that ALWAYS works offline/keyless.
  DescriptionSearchPlan buildOfflineHeuristicPlan(String rawDescription) {
    final lower = rawDescription.toLowerCase();
    final tokens = TextSimilarity.tokenize(rawDescription, removeStopWords: true);

    // 1. Score intents
    String bestIntent = 'general_memory';
    int bestScore = 0;
    _intentKeywords.forEach((intent, vocab) {
      int score = 0;
      for (final word in vocab) {
        if (word.contains('-')) {
          if (lower.contains(word)) score += 3;
        } else if (tokens.contains(word)) {
          score += 2;
        } else if (lower.contains(word) && word.length >= 4) {
          score += 1;
        }
      }
      if (score > bestScore) {
        bestScore = score;
        bestIntent = intent;
      }
    });

    // 2. Extract years & decades (e.g. "early 2010s", "1990s", "90s", "2014")
    final years = <String>{};
    for (final m in RegExp(r'\b(19\d{2}|20\d{2})\b').allMatches(rawDescription)) {
      years.add(m.group(1)!);
    }
    final decadeMatch =
        RegExp(r'\b(early|mid|late)?\s*(19\d0|20\d0)s\b', caseSensitive: false)
            .firstMatch(rawDescription);
    String? decadeHint;
    if (decadeMatch != null) {
      final modifier = decadeMatch.group(1)?.toLowerCase();
      final baseYear = int.tryParse(decadeMatch.group(2) ?? '');
      decadeHint = '${decadeMatch.group(2)}s';
      if (baseYear != null) {
        if (modifier == 'early') {
          years.addAll([
            '$baseYear',
            '${baseYear + 1}',
            '${baseYear + 2}',
            '${baseYear + 3}',
          ]);
        } else if (modifier == 'mid') {
          years.addAll(['${baseYear + 4}', '${baseYear + 5}', '${baseYear + 6}']);
        } else if (modifier == 'late') {
          years.addAll(['${baseYear + 7}', '${baseYear + 8}', '${baseYear + 9}']);
        } else {
          years.add('$baseYear');
        }
      }
    }

    // 3. Extract quoted phrases & capitalized proper nouns
    final quotedPhrases = RegExp(r'"([^"]{3,80})"')
        .allMatches(rawDescription)
        .map((m) => m.group(1)!.trim())
        .toList();

    final capitalizedEntities = RegExp(r'\b([A-Z][a-zA-Z0-9\-]{1,25}(?:\s+[A-Z][a-zA-Z0-9\-]{1,25})*)\b')
        .allMatches(rawDescription)
        .map((m) => m.group(1)!.trim())
        .where(
          (e) => !TextSimilarity.stopWords.contains(e.toLowerCase()),
        )
        .toSet()
        .toList();

    // 4. Filter generic meta-descriptors to keep high-signal clue nouns/adjectives
    const metaNoise = {
      'movie',
      'film',
      'show',
      'song',
      'video',
      'paper',
      'pdf',
      'book',
      'article',
      'website',
      'page',
      'scene',
      'guy',
      'girl',
      'man',
      'woman',
      'person',
      'people',
      'called',
      'named',
      'where',
      'whose',
      'about',
    };

    final coreClues = <String>[
      ...quotedPhrases,
      ...capitalizedEntities,
      ...tokens.where((t) => !metaNoise.contains(t)),
    ];

    final dedupedClues = <String>[];
    final seenClue = <String>{};
    for (final c in coreClues) {
      final norm = c.trim().toLowerCase();
      if (norm.length >= 2 && seenClue.add(norm)) {
        dedupedClues.add(c.trim());
      }
    }

    final topKeywords = tokens
        .where((t) => !metaNoise.contains(t))
        .take(8)
        .toList();
    final conciseCore =
        topKeywords.isNotEmpty ? topKeywords.join(' ') : tokens.take(6).join(' ');

    // 5. Target subreddits based on intent
    final subreddits = switch (bestIntent) {
      'movie_tv' => ['tipofmytongue', 'movies', 'scifi'],
      'music_audio' => ['NameThatSong', 'tipofmytongue', 'Music'],
      'paper_pdf' => ['AskScience', 'Scholar', 'HelpMeFind'],
      'anime_art' => ['anime', 'tipofmytongue', 'WhatAWeeb'],
      'code_repo' => ['opensource', 'commandline', 'programming'],
      'product' => ['whatisthisthing', 'HelpMeFind'],
      'visual_meme' => ['HelpMeFind', 'MemeTemplatesOfficial', 'tipofmytongue'],
      _ => ['tipofmytongue', 'HelpMeFind', 'whatisthisthing'],
    };

    // 6. Generate precision dork & multi-angle queries
    final dorks = <String>[];
    switch (bestIntent) {
      case 'movie_tv':
        dorks.add(
          'movie $conciseCore ${decadeHint ?? (years.isNotEmpty ? years.first : '')}'
              .trim(),
        );
        dorks.add('site:reddit.com/r/tipofmytongue movie $conciseCore');
        dorks.add('site:imdb.com OR site:wikipedia.org film plot $conciseCore');
        break;
      case 'music_audio':
        dorks.add('song music video $conciseCore');
        dorks.add('site:reddit.com/r/NameThatSong $conciseCore');
        dorks.add('site:reddit.com/r/tipofmytongue song $conciseCore');
        break;
      case 'paper_pdf':
        dorks.add('filetype:pdf $conciseCore');
        dorks.add(
          '${capitalizedEntities.isNotEmpty ? capitalizedEntities.join(' ') : ''} research paper $conciseCore'
              .trim(),
        );
        dorks.add('site:arxiv.org OR site:edu $conciseCore');
        break;
      case 'anime_art':
        dorks.add('anime scene $conciseCore');
        dorks.add('site:myanimelist.net OR site:anilist.co $conciseCore');
        dorks.add('site:reddit.com/r/tipofmytongue anime $conciseCore');
        break;
      case 'code_repo':
        dorks.add('site:github.com $conciseCore');
        dorks.add('open source repository $conciseCore');
        break;
      case 'product':
        dorks.add('site:reddit.com/r/whatisthisthing $conciseCore');
        dorks.add('site:reddit.com/r/HelpMeFind $conciseCore');
        dorks.add('$conciseCore product identify');
        break;
      default:
        dorks.add(conciseCore.isNotEmpty ? conciseCore : rawDescription);
        dorks.add('site:reddit.com/r/tipofmytongue $conciseCore');
        dorks.add('site:reddit.com/r/HelpMeFind $conciseCore');
    }

    if (quotedPhrases.isNotEmpty) {
      dorks.insert(0, '"${quotedPhrases.first}" $conciseCore'.trim());
    }

    final semanticQuery = conciseCore.isNotEmpty ? conciseCore : rawDescription;

    return DescriptionSearchPlan(
      detectedIntent: bestIntent,
      usedAiPlanner: false,
      plannerEngine: 'Offline Heuristic NLP',
      exactDorkQueries: dorks.take(5).toList(),
      semanticQuery: semanticQuery,
      clueTokens: dedupedClues.take(14).toList(),
      targetSubreddits: subreddits,
      extractedYears: years.toList(),
    );
  }
}
