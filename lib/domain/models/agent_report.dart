/// Single reasoning / execution step recorded by the Idris Detective Agent.
class AgentTraceStep {
  final String stage; // understanding, hypothesizing, searching, refining, verifying, synthesizing
  final String title;
  final String detail;
  final List<String> queries;
  final int durationMs;

  const AgentTraceStep({
    required this.stage,
    required this.title,
    required this.detail,
    this.queries = const [],
    this.durationMs = 0,
  });

  Map<String, dynamic> toJson() => {
        'stage': stage,
        'title': title,
        'detail': detail,
        'queries': queries,
        'durationMs': durationMs,
      };

  factory AgentTraceStep.fromJson(Map<String, dynamic> json) {
    return AgentTraceStep(
      stage: (json['stage'] as String?) ?? 'searching',
      title: (json['title'] as String?) ?? '',
      detail: (json['detail'] as String?) ?? '',
      queries: List<String>.from(json['queries'] as List? ?? const []),
      durationMs: (json['durationMs'] as int?) ?? 0,
    );
  }
}

/// A candidate identity / title / entity hypothesized by the Search Agent
/// from a natural-language description, optionally verified against live hits.
class AgentCandidateHypothesis {
  final String name;
  final String kind;
  final String rationale;
  final double confidence; // 0.0 .. 1.0
  final bool verifiedBySearch;
  final String? verifiedUrl;

  const AgentCandidateHypothesis({
    required this.name,
    this.kind = 'Match',
    this.rationale = '',
    this.confidence = 0.5,
    this.verifiedBySearch = false,
    this.verifiedUrl,
  });

  AgentCandidateHypothesis copyWith({
    String? name,
    String? kind,
    String? rationale,
    double? confidence,
    bool? verifiedBySearch,
    String? verifiedUrl,
  }) {
    return AgentCandidateHypothesis(
      name: name ?? this.name,
      kind: kind ?? this.kind,
      rationale: rationale ?? this.rationale,
      confidence: confidence ?? this.confidence,
      verifiedBySearch: verifiedBySearch ?? this.verifiedBySearch,
      verifiedUrl: verifiedUrl ?? this.verifiedUrl,
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'kind': kind,
        'rationale': rationale,
        'confidence': confidence,
        'verifiedBySearch': verifiedBySearch,
        'verifiedUrl': verifiedUrl,
      };

  factory AgentCandidateHypothesis.fromJson(Map<String, dynamic> json) {
    return AgentCandidateHypothesis(
      name: (json['name'] as String?) ?? '',
      kind: (json['kind'] as String?) ?? 'Match',
      rationale: (json['rationale'] as String?) ?? '',
      confidence: (json['confidence'] as num?)?.toDouble() ?? 0.5,
      verifiedBySearch: (json['verifiedBySearch'] as bool?) ?? false,
      verifiedUrl: json['verifiedUrl'] as String?,
    );
  }
}

/// Complete live & final output produced by the Idris Reverse-Search Agent.
class AgentReport {
  final bool usedAiAgent;
  final String agentEngine;
  final String understoodIntent;
  final String? directAnswer;
  final String? answerExplanation;
  final double answerConfidence; // 0.0 .. 1.0
  final String? primaryVerifiedUrl;
  final List<AgentCandidateHypothesis> candidates;
  final List<AgentTraceStep> traceSteps;
  final List<String> followUpSuggestions;
  final List<String> agentVerifiedUrls;
  final int totalRounds;
  final bool isThinking;
  final String? statusMessage;
  final bool hasInputConflict;
  final String? conflictSummary;
  final String? fileEntitySummary;
  final String? textQuerySummary;

  const AgentReport({
    required this.usedAiAgent,
    required this.agentEngine,
    required this.understoodIntent,
    this.directAnswer,
    this.answerExplanation,
    this.answerConfidence = 0.0,
    this.primaryVerifiedUrl,
    this.candidates = const [],
    this.traceSteps = const [],
    this.followUpSuggestions = const [],
    this.agentVerifiedUrls = const [],
    this.totalRounds = 1,
    this.isThinking = false,
    this.statusMessage,
    this.hasInputConflict = false,
    this.conflictSummary,
    this.fileEntitySummary,
    this.textQuerySummary,
  });

  AgentReport copyWith({
    bool? usedAiAgent,
    String? agentEngine,
    String? understoodIntent,
    String? directAnswer,
    String? answerExplanation,
    double? answerConfidence,
    String? primaryVerifiedUrl,
    List<AgentCandidateHypothesis>? candidates,
    List<AgentTraceStep>? traceSteps,
    List<String>? followUpSuggestions,
    List<String>? agentVerifiedUrls,
    int? totalRounds,
    bool? isThinking,
    String? statusMessage,
    bool clearStatusMessage = false,
    bool? hasInputConflict,
    String? conflictSummary,
    String? fileEntitySummary,
    String? textQuerySummary,
  }) {
    return AgentReport(
      usedAiAgent: usedAiAgent ?? this.usedAiAgent,
      agentEngine: agentEngine ?? this.agentEngine,
      understoodIntent: understoodIntent ?? this.understoodIntent,
      directAnswer: directAnswer ?? this.directAnswer,
      answerExplanation: answerExplanation ?? this.answerExplanation,
      answerConfidence: answerConfidence ?? this.answerConfidence,
      primaryVerifiedUrl: primaryVerifiedUrl ?? this.primaryVerifiedUrl,
      candidates: candidates ?? this.candidates,
      traceSteps: traceSteps ?? this.traceSteps,
      followUpSuggestions: followUpSuggestions ?? this.followUpSuggestions,
      agentVerifiedUrls: agentVerifiedUrls ?? this.agentVerifiedUrls,
      totalRounds: totalRounds ?? this.totalRounds,
      isThinking: isThinking ?? this.isThinking,
      statusMessage:
          clearStatusMessage ? null : (statusMessage ?? this.statusMessage),
      hasInputConflict: hasInputConflict ?? this.hasInputConflict,
      conflictSummary: conflictSummary ?? this.conflictSummary,
      fileEntitySummary: fileEntitySummary ?? this.fileEntitySummary,
      textQuerySummary: textQuerySummary ?? this.textQuerySummary,
    );
  }

  Map<String, dynamic> toJson() => {
        'usedAiAgent': usedAiAgent,
        'agentEngine': agentEngine,
        'understoodIntent': understoodIntent,
        'directAnswer': directAnswer,
        'answerExplanation': answerExplanation,
        'answerConfidence': answerConfidence,
        'primaryVerifiedUrl': primaryVerifiedUrl,
        'candidates': candidates.map((c) => c.toJson()).toList(),
        'traceSteps': traceSteps.map((s) => s.toJson()).toList(),
        'followUpSuggestions': followUpSuggestions,
        'agentVerifiedUrls': agentVerifiedUrls,
        'totalRounds': totalRounds,
        'isThinking': isThinking,
        'statusMessage': statusMessage,
        'hasInputConflict': hasInputConflict,
        'conflictSummary': conflictSummary,
        'fileEntitySummary': fileEntitySummary,
        'textQuerySummary': textQuerySummary,
      };

  factory AgentReport.fromJson(Map<String, dynamic> json) {
    return AgentReport(
      usedAiAgent: (json['usedAiAgent'] as bool?) ?? false,
      agentEngine:
          (json['agentEngine'] as String?) ?? 'Idris Heuristic Detective Agent',
      understoodIntent: (json['understoodIntent'] as String?) ?? '',
      directAnswer: json['directAnswer'] as String?,
      answerExplanation: json['answerExplanation'] as String?,
      answerConfidence:
          (json['answerConfidence'] as num?)?.toDouble() ?? 0.0,
      primaryVerifiedUrl: json['primaryVerifiedUrl'] as String?,
      candidates: (json['candidates'] as List? ?? const [])
          .map(
            (e) => AgentCandidateHypothesis.fromJson(
              Map<String, dynamic>.from(e as Map),
            ),
          )
          .toList(),
      traceSteps: (json['traceSteps'] as List? ?? const [])
          .map(
            (e) => AgentTraceStep.fromJson(Map<String, dynamic>.from(e as Map)),
          )
          .toList(),
      followUpSuggestions:
          List<String>.from(json['followUpSuggestions'] as List? ?? const []),
      agentVerifiedUrls:
          List<String>.from(json['agentVerifiedUrls'] as List? ?? const []),
      totalRounds: (json['totalRounds'] as int?) ?? 1,
      isThinking: (json['isThinking'] as bool?) ?? false,
      statusMessage: json['statusMessage'] as String?,
      hasInputConflict: (json['hasInputConflict'] as bool?) ?? false,
      conflictSummary: json['conflictSummary'] as String?,
      fileEntitySummary: json['fileEntitySummary'] as String?,
      textQuerySummary: json['textQuerySummary'] as String?,
    );
  }
}
