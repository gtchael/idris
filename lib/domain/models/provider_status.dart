/// Real-time execution state of a provider in the Live Engine Radar Strip.
enum EngineRunState {
  idle,
  querying,
  completed,
  empty,
  timeout,
  rateLimited,
  error,
  skippedKeyNeeded,
  disabled,
}

/// Snapshot of a single search engine's live execution status.
class ProviderRunStatus {
  final String providerId;
  final String providerName;
  final EngineRunState state;
  final int hitCount;
  final int latencyMs;
  final String? errorMessage;
  final bool requiresKey;

  const ProviderRunStatus({
    required this.providerId,
    required this.providerName,
    required this.state,
    this.hitCount = 0,
    this.latencyMs = 0,
    this.errorMessage,
    this.requiresKey = false,
  });

  ProviderRunStatus copyWith({
    EngineRunState? state,
    int? hitCount,
    int? latencyMs,
    String? errorMessage,
  }) {
    return ProviderRunStatus(
      providerId: providerId,
      providerName: providerName,
      state: state ?? this.state,
      hitCount: hitCount ?? this.hitCount,
      latencyMs: latencyMs ?? this.latencyMs,
      errorMessage: errorMessage ?? this.errorMessage,
      requiresKey: requiresKey,
    );
  }

  String get radarBadgeLabel {
    switch (state) {
      case EngineRunState.idle:
        return 'Idle';
      case EngineRunState.querying:
        return 'Querying...';
      case EngineRunState.completed:
        return '$hitCount hits · ${latencyMs}ms';
      case EngineRunState.empty:
        return '0 hits · ${latencyMs}ms';
      case EngineRunState.timeout:
        return 'Timeout';
      case EngineRunState.rateLimited:
        return 'Rate Limited';
      case EngineRunState.error:
        return 'Error';
      case EngineRunState.skippedKeyNeeded:
        return 'Key Needed';
      case EngineRunState.disabled:
        return 'Disabled';
    }
  }

  Map<String, dynamic> toJson() => {
        'providerId': providerId,
        'providerName': providerName,
        'state': state.name,
        'hitCount': hitCount,
        'latencyMs': latencyMs,
        'errorMessage': errorMessage,
        'requiresKey': requiresKey,
      };

  factory ProviderRunStatus.fromJson(Map<String, dynamic> json) {
    return ProviderRunStatus(
      providerId: (json['providerId'] as String?) ?? '',
      providerName: (json['providerName'] as String?) ?? '',
      state: EngineRunState.values.firstWhere(
        (e) => e.name == json['state'],
        orElse: () => EngineRunState.completed,
      ),
      hitCount: (json['hitCount'] as int?) ?? 0,
      latencyMs: (json['latencyMs'] as int?) ?? 0,
      errorMessage: json['errorMessage'] as String?,
      requiresKey: (json['requiresKey'] as bool?) ?? false,
    );
  }
}

/// Live connection ping result in the Provider Vault.
class ProviderPingResult {
  final bool success;
  final int latencyMs;
  final String message;

  const ProviderPingResult({
    required this.success,
    required this.latencyMs,
    required this.message,
  });
}
