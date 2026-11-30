import '../../core/network/dio_client.dart';
import '../../domain/interfaces/search_provider.dart';
import 'keyed/audd_provider.dart';
import 'keyed/brave_search_provider.dart';
import 'keyed/core_ac_provider.dart';
import 'keyed/exa_provider.dart';
import 'keyed/firecrawl_provider.dart';
import 'keyed/gemini_planner_provider.dart';
import 'keyed/github_search_provider.dart';
import 'keyed/google_vision_provider.dart';
import 'keyed/saucenao_provider.dart';
import 'keyed/semantic_scholar_provider.dart';
import 'keyed/serpapi_lens_provider.dart';
import 'keyed/serpapi_yandex_provider.dart';
import 'keyed/serper_provider.dart';
import 'keyed/tavily_provider.dart';
import 'keyed/tmdb_provider.dart';
import 'keyless/arxiv_provider.dart';
import 'keyless/crossref_provider.dart';
import 'keyless/duckduckgo_provider.dart';
import 'keyless/hacker_news_provider.dart';
import 'keyless/internet_archive_provider.dart';
import 'keyless/musicbrainz_provider.dart';
import 'keyless/open_library_provider.dart';
import 'keyless/openalex_provider.dart';
import 'keyless/openverse_provider.dart';
import 'keyless/reddit_search_provider.dart';
import 'keyless/searxng_provider.dart';
import 'keyless/trace_moe_provider.dart';
import 'keyless/wikimedia_commons_provider.dart';
import 'keyless/wikipedia_provider.dart';

/// Central registry instantiating all 29 keyless and free-tier keyed search providers.
class ProviderRegistry {
  final DioClient _client;
  late final GeminiPlannerProvider geminiPlanner;
  late final List<SearchProvider> allProviders;
  late final Map<String, SearchProvider> _byId;

  ProviderRegistry(this._client) {
    geminiPlanner = GeminiPlannerProvider(_client);
    allProviders = [
      // Group A: Keyless / Zero-Setup Free Providers
      WikipediaProvider(_client),
      WikimediaCommonsProvider(_client),
      OpenverseProvider(_client),
      TraceMoeProvider(_client),
      OpenAlexProvider(_client),
      CrossrefProvider(_client),
      ArxivProvider(_client),
      InternetArchiveProvider(_client),
      OpenLibraryProvider(_client),
      HackerNewsProvider(_client),
      RedditSearchProvider(_client),
      DuckDuckGoProvider(_client),
      MusicBrainzProvider(_client),
      GithubSearchProvider(_client),
      SearxngProvider(_client),

      // Group B: Free-Tier API Key Providers
      geminiPlanner,
      TavilyProvider(_client),
      ExaProvider(_client),
      SerperProvider(_client),
      SerpApiLensProvider(_client),
      SerpApiYandexProvider(_client),
      BraveSearchProvider(_client),
      SauceNaoProvider(_client),
      GoogleVisionProvider(_client),
      SemanticScholarProvider(_client),
      CoreAcProvider(_client),
      TmdbProvider(_client),
      AuddProvider(_client),
      FirecrawlProvider(_client),
    ];
    _byId = {for (final p in allProviders) p.id: p};
  }

  SearchProvider? byId(String id) => _byId[id];
}
