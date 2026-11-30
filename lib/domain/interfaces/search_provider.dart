import 'package:dio/dio.dart';

import '../models/provider_result.dart';
import '../models/provider_status.dart';
import '../models/search_modality.dart';
import '../models/search_request.dart';

/// Contract implemented by all 25+ keyless and free-tier keyed search providers.
abstract class SearchProvider {
  /// Stable identifier matching [ProviderCatalog].
  String get id;

  /// Human-readable engine name.
  String get name;

  /// True when an API key (or configured endpoint) is required before querying.
  bool get requiresApiKey;

  /// Modalities this provider can meaningfully search.
  Set<SearchModality> get supportedModalities;

  /// Provider authority weight for Reciprocal Rank Fusion (typically 0.8 .. 1.4).
  double get trustWeight;

  /// Whether this engine is eligible during `Fast Sweep` mode.
  bool get supportsFastSweep;

  /// Executes real HTTP search calls, parses responses, and returns normalized hits.
  Future<List<ProviderResult>> search(
    SearchRequest request, {
    String? apiKey,
    CancelToken? cancelToken,
  });

  /// Executes a lightweight live connectivity/credential check for the Provider Vault.
  Future<ProviderPingResult> testConnection({String? apiKey});
}
