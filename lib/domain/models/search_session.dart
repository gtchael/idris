import 'dart:convert';

import 'agent_report.dart';
import 'fused_result.dart';
import 'provider_status.dart';
import 'search_request.dart';

/// Complete or streaming search session persisted locally in SQLite.
class SearchSession {
  final String id;
  final SearchRequest request;
  final List<FusedResult> results;
  final Map<String, ProviderRunStatus> providerStatuses;
  final AgentReport? agentReport;
  final bool isComplete;
  final bool fromCache;
  final int totalLatencyMs;
  final DateTime createdAt;
  final String? pinnedCollection;

  const SearchSession({
    required this.id,
    required this.request,
    required this.results,
    required this.providerStatuses,
    this.agentReport,
    this.isComplete = false,
    this.fromCache = false,
    this.totalLatencyMs = 0,
    required this.createdAt,
    this.pinnedCollection,
  });

  int get activeEngineCount => providerStatuses.values
      .where(
        (s) =>
            s.state == EngineRunState.querying ||
            s.state == EngineRunState.completed ||
            s.state == EngineRunState.empty ||
            s.state == EngineRunState.timeout ||
            s.state == EngineRunState.rateLimited ||
            s.state == EngineRunState.error,
      )
      .length;

  int get respondingEngineCount => providerStatuses.values
      .where(
        (s) =>
            s.state == EngineRunState.completed ||
            s.state == EngineRunState.empty,
      )
      .length;

  SearchSession copyWith({
    SearchRequest? request,
    List<FusedResult>? results,
    Map<String, ProviderRunStatus>? providerStatuses,
    AgentReport? agentReport,
    bool? isComplete,
    bool? fromCache,
    int? totalLatencyMs,
    String? pinnedCollection,
    bool clearPinnedCollection = false,
  }) {
    return SearchSession(
      id: id,
      request: request ?? this.request,
      results: results ?? this.results,
      providerStatuses: providerStatuses ?? this.providerStatuses,
      agentReport: agentReport ?? this.agentReport,
      isComplete: isComplete ?? this.isComplete,
      fromCache: fromCache ?? this.fromCache,
      totalLatencyMs: totalLatencyMs ?? this.totalLatencyMs,
      createdAt: createdAt,
      pinnedCollection: clearPinnedCollection
          ? null
          : (pinnedCollection ?? this.pinnedCollection),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'request': request.toJson(),
        'results': results.map((r) => r.toJson()).toList(),
        'providerStatuses': providerStatuses.map(
          (k, v) => MapEntry(k, v.toJson()),
        ),
        'agentReport': agentReport?.toJson(),
        'isComplete': isComplete,
        'fromCache': fromCache,
        'totalLatencyMs': totalLatencyMs,
        'createdAt': createdAt.toIso8601String(),
        'pinnedCollection': pinnedCollection,
      };

  factory SearchSession.fromJson(Map<String, dynamic> json) {
    final statusesRaw =
        Map<String, dynamic>.from(json['providerStatuses'] as Map? ?? const {});
    return SearchSession(
      id: (json['id'] as String?) ?? '',
      request: SearchRequest.fromJson(
        Map<String, dynamic>.from(json['request'] as Map? ?? const {}),
      ),
      results: (json['results'] as List? ?? const [])
          .map((e) => FusedResult.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      providerStatuses: statusesRaw.map(
        (k, v) => MapEntry(
          k,
          ProviderRunStatus.fromJson(Map<String, dynamic>.from(v as Map)),
        ),
      ),
      agentReport: json['agentReport'] != null
          ? AgentReport.fromJson(
              Map<String, dynamic>.from(json['agentReport'] as Map),
            )
          : null,
      isComplete: (json['isComplete'] as bool?) ?? true,
      fromCache: (json['fromCache'] as bool?) ?? false,
      totalLatencyMs: (json['totalLatencyMs'] as int?) ?? 0,
      createdAt: DateTime.tryParse((json['createdAt'] as String?) ?? '') ??
          DateTime.now(),
      pinnedCollection: json['pinnedCollection'] as String?,
    );
  }

  /// Generates a clean Markdown investigative dossier for 1-tap share/export.
  String toMarkdownReport() {
    final buf = StringBuffer();
    buf.writeln('# Idris Investigation Report');
    buf.writeln();
    buf.writeln('- **Session ID:** `$id`');
    buf.writeln('- **Timestamp:** `${createdAt.toIso8601String()}`');
    buf.writeln('- **Modality:** ${request.modality.pillLabel}');
    buf.writeln('- **Depth:** ${request.depth.label}');
    buf.writeln('- **Query:** ${request.displaySummary}');
    if (pinnedCollection != null && pinnedCollection!.isNotEmpty) {
      buf.writeln('- **Collection:** $pinnedCollection');
    }
    if (request.artifact.perceptualHash != null) {
      buf.writeln('- **pHash:** `${request.artifact.perceptualHash}`');
    }
    if (request.artifact.sha256Hex != null) {
      buf.writeln('- **SHA-256:** `${request.artifact.sha256Hex}`');
    }
    buf.writeln(
      '- **Engines Queried:** $respondingEngineCount/$activeEngineCount responded (${totalLatencyMs}ms)',
    );
    if (agentReport != null) {
      buf.writeln();
      buf.writeln('## Detective Agent Synthesis (${agentReport!.agentEngine})');
      buf.writeln('- **Understood Intent:** ${agentReport!.understoodIntent}');
      if (agentReport!.directAnswer != null &&
          agentReport!.directAnswer!.isNotEmpty) {
        buf.writeln(
          '- **Agent Verdict:** ${agentReport!.directAnswer} (${(agentReport!.answerConfidence * 100).round()}% confidence)',
        );
      }
      if (agentReport!.answerExplanation != null &&
          agentReport!.answerExplanation!.isNotEmpty) {
        buf.writeln('- **Reasoning:** ${agentReport!.answerExplanation}');
      }
    }
    buf.writeln();
    buf.writeln('## Ranked Consensus Matches (${results.length})');
    buf.writeln();
    for (int i = 0; i < results.length && i < 25; i++) {
      final r = results[i];
      buf.writeln(
        '### ${i + 1}. [${r.title}](${r.canonicalUrl}) — ${r.confidenceScore.toStringAsFixed(0)}% Confidence',
      );
      buf.writeln(
        '- **Domain:** `${r.domain}` | **Verified By (${r.consensusCount}):** ${r.matchedByProviderNames.join(', ')}',
      );
      if (r.matchedClues.isNotEmpty) {
        buf.writeln('- **Matched Clues:** ${r.matchedClues.join(', ')}');
      }
      if (r.snippet.isNotEmpty) {
        buf.writeln('- **Excerpt:** ${r.snippet}');
      }
      buf.writeln();
    }
    return buf.toString();
  }

  String toPrettyJsonReport() {
    return const JsonEncoder.withIndent('  ').convert(toJson());
  }
}
