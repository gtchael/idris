import '../../domain/models/search_modality.dart';

enum ProviderTierGroup {
  keyless,
  freeTierKeyed;

  String get title => this == ProviderTierGroup.keyless
      ? 'Group A · Keyless Engines (Active Immediately)'
      : 'Group B · Free-Tier API Key Engines (No Paid Plan Needed)';
}

class ProviderCatalogEntry {
  final String id;
  final String name;
  final String subtitle;
  final ProviderTierGroup group;
  final bool requiresKey;
  final String envVarName;
  final String freeTierQuota;
  final String signupUrl;
  final String keyHint;
  final String setupInstructions;
  final List<SearchModality> modalities;

  const ProviderCatalogEntry({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.group,
    required this.requiresKey,
    required this.envVarName,
    required this.freeTierQuota,
    required this.signupUrl,
    required this.keyHint,
    required this.setupInstructions,
    required this.modalities,
  });
}

/// Complete catalog of all 25 engines/planners integrated in Idris.
abstract final class ProviderCatalog {
  static const List<ProviderCatalogEntry> entries = [
    // =========================================================================
    // GROUP A: KEYLESS / ZERO-SETUP FREE PROVIDERS (ACTIVE OUT OF THE BOX)
    // =========================================================================
    ProviderCatalogEntry(
      id: 'wikipedia',
      name: 'Wikipedia MediaWiki',
      subtitle: 'Encyclopedic entities, plot summaries, historical facts & concepts',
      group: ProviderTierGroup.keyless,
      requiresKey: false,
      envVarName: '',
      freeTierQuota: 'Unlimited free public REST/Action API',
      signupUrl: 'https://www.mediawiki.org/wiki/API:Main_page',
      keyHint: 'No API key required',
      setupInstructions: 'Active automatically out of the box.',
      modalities: [
        SearchModality.description,
        SearchModality.exactText,
        SearchModality.pdf,
        SearchModality.document,
      ],
    ),
    ProviderCatalogEntry(
      id: 'wikimedia_commons',
      name: 'Wikimedia Commons',
      subtitle: 'Exact SHA-1 media hash lookup & 100M+ public-domain photos/files',
      group: ProviderTierGroup.keyless,
      requiresKey: false,
      envVarName: '',
      freeTierQuota: 'Unlimited free public MediaWiki API',
      signupUrl: 'https://commons.wikimedia.org/wiki/Commons:API',
      keyHint: 'No API key required',
      setupInstructions:
          'Active automatically. Computes local SHA-1 on attached images/videos for exact file hits plus OCR/caption search.',
      modalities: [
        SearchModality.image,
        SearchModality.video,
        SearchModality.description,
      ],
    ),
    ProviderCatalogEntry(
      id: 'openverse',
      name: 'Openverse Media',
      subtitle: '800M+ Creative Commons images & audio tracks across the web',
      group: ProviderTierGroup.keyless,
      requiresKey: false,
      envVarName: 'OPENVERSE_TOKEN',
      freeTierQuota: 'Free anonymous rate limit (optional OAuth token raises quota)',
      signupUrl: 'https://api.openverse.org/v1/',
      keyHint: 'Optional Bearer token (works keyless)',
      setupInstructions:
          'Works immediately without a key. Optional registration increases hourly rate limits.',
      modalities: [
        SearchModality.image,
        SearchModality.audio,
        SearchModality.video,
        SearchModality.description,
      ],
    ),
    ProviderCatalogEntry(
      id: 'trace_moe',
      name: 'trace.moe Visual Anime',
      subtitle: 'Pixel-level anime screenshot & video keyframe match with episode + timestamp',
      group: ProviderTierGroup.keyless,
      requiresKey: false,
      envVarName: 'TRACE_MOE_API_KEY',
      freeTierQuota: '1,000 free image/frame searches per month keyless',
      signupUrl: 'https://soruly.github.io/trace.moe-api/',
      keyHint: 'Optional trace.moe key (works keyless)',
      setupInstructions:
          'Active immediately out of the box! Uploads image/keyframe bytes directly via multipart POST.',
      modalities: [
        SearchModality.image,
        SearchModality.video,
      ],
    ),
    ProviderCatalogEntry(
      id: 'openalex',
      name: 'OpenAlex Scholarly Graph',
      subtitle: '250M+ scholarly works, open PDFs, DOIs, citations & scientific concepts',
      group: ProviderTierGroup.keyless,
      requiresKey: false,
      envVarName: 'OPENALEX_EMAIL',
      freeTierQuota: '100,000 free calls/day (polite pool)',
      signupUrl: 'https://docs.openalex.org/',
      keyHint: 'Optional contact email for polite pool',
      setupInstructions:
          'Active out of the box. Optionally enter your email address to join the faster OpenAlex Polite Pool.',
      modalities: [
        SearchModality.pdf,
        SearchModality.document,
        SearchModality.description,
        SearchModality.exactText,
      ],
    ),
    ProviderCatalogEntry(
      id: 'crossref',
      name: 'Crossref DOI Registry',
      subtitle: 'Official academic DOI resolver, bibliographic titles, authors & publishers',
      group: ProviderTierGroup.keyless,
      requiresKey: false,
      envVarName: '',
      freeTierQuota: 'Unlimited public REST API (50 req/s polite)',
      signupUrl: 'https://www.crossref.org/documentation/retrieve-metadata/rest-api/',
      keyHint: 'No API key required',
      setupInstructions: 'Active automatically out of the box.',
      modalities: [
        SearchModality.pdf,
        SearchModality.document,
        SearchModality.description,
        SearchModality.exactText,
      ],
    ),
    ProviderCatalogEntry(
      id: 'arxiv',
      name: 'arXiv Preprints',
      subtitle: 'STEM PDFs, CS/Physics/Math preprints, arXiv IDs & abstract matching',
      group: ProviderTierGroup.keyless,
      requiresKey: false,
      envVarName: '',
      freeTierQuota: 'Unlimited free public Atom XML API',
      signupUrl: 'https://info.arxiv.org/help/api/index.html',
      keyHint: 'No API key required',
      setupInstructions: 'Active automatically out of the box.',
      modalities: [
        SearchModality.pdf,
        SearchModality.document,
        SearchModality.description,
        SearchModality.exactText,
      ],
    ),
    ProviderCatalogEntry(
      id: 'internet_archive',
      name: 'Internet Archive & Wayback CDX',
      subtitle: 'Wayback URL snapshots + archived PDFs, books, vintage video & audio',
      group: ProviderTierGroup.keyless,
      requiresKey: false,
      envVarName: '',
      freeTierQuota: 'Free public AdvancedSearch & Wayback CDX APIs',
      signupUrl: 'https://archive.org/developers/',
      keyHint: 'No API key required',
      setupInstructions: 'Active automatically out of the box.',
      modalities: [
        SearchModality.description,
        SearchModality.pdf,
        SearchModality.document,
        SearchModality.video,
        SearchModality.audio,
        SearchModality.exactText,
      ],
    ),
    ProviderCatalogEntry(
      id: 'open_library',
      name: 'Open Library Books',
      subtitle: 'ISBN lookup, book titles, authors, plot subjects & quote clues',
      group: ProviderTierGroup.keyless,
      requiresKey: false,
      envVarName: '',
      freeTierQuota: 'Free public JSON Search & Books API',
      signupUrl: 'https://openlibrary.org/developers/api',
      keyHint: 'No API key required',
      setupInstructions: 'Active automatically out of the box.',
      modalities: [
        SearchModality.description,
        SearchModality.pdf,
        SearchModality.document,
        SearchModality.exactText,
      ],
    ),
    ProviderCatalogEntry(
      id: 'hacker_news',
      name: 'Hacker News (Algolia)',
      subtitle: 'Deep tech discussions, obscure blogs, repos, papers & Show HN',
      group: ProviderTierGroup.keyless,
      requiresKey: false,
      envVarName: '',
      freeTierQuota: '10,000 free requests/hour',
      signupUrl: 'https://hn.algolia.com/api',
      keyHint: 'No API key required',
      setupInstructions: 'Active automatically out of the box.',
      modalities: [
        SearchModality.description,
        SearchModality.exactText,
        SearchModality.pdf,
        SearchModality.document,
      ],
    ),
    ProviderCatalogEntry(
      id: 'reddit',
      name: 'Reddit Detective Communities',
      subtitle: 'Public JSON + targeted r/tipofmytongue, r/HelpMeFind, r/whatisthisthing, r/NameThatSong',
      group: ProviderTierGroup.keyless,
      requiresKey: false,
      envVarName: '',
      freeTierQuota: 'Free public JSON endpoints (~10-30 req/min)',
      signupUrl: 'https://www.reddit.com/dev/api/',
      keyHint: 'No API key required',
      setupInstructions: 'Active automatically out of the box.',
      modalities: [
        SearchModality.description,
        SearchModality.image,
        SearchModality.video,
        SearchModality.audio,
        SearchModality.exactText,
      ],
    ),
    ProviderCatalogEntry(
      id: 'duckduckgo',
      name: 'DuckDuckGo Web & Instant',
      subtitle: 'Keyless Instant Answer JSON + lightweight HTML web search parser',
      group: ProviderTierGroup.keyless,
      requiresKey: false,
      envVarName: '',
      freeTierQuota: 'Free public web & instant answer access',
      signupUrl: 'https://duckduckgo.com/',
      keyHint: 'No API key required',
      setupInstructions: 'Active automatically out of the box.',
      modalities: [
        SearchModality.description,
        SearchModality.image,
        SearchModality.video,
        SearchModality.pdf,
        SearchModality.document,
        SearchModality.audio,
        SearchModality.exactText,
      ],
    ),
    ProviderCatalogEntry(
      id: 'musicbrainz',
      name: 'MusicBrainz Encyclopedia',
      subtitle: 'Open music encyclopedia for recordings, artists, releases & audio clues',
      group: ProviderTierGroup.keyless,
      requiresKey: false,
      envVarName: '',
      freeTierQuota: 'Free public JSON API (1 req/sec with User-Agent)',
      signupUrl: 'https://musicbrainz.org/doc/MusicBrainz_API',
      keyHint: 'No API key required',
      setupInstructions: 'Active automatically out of the box.',
      modalities: [
        SearchModality.audio,
        SearchModality.description,
        SearchModality.exactText,
      ],
    ),
    ProviderCatalogEntry(
      id: 'github_search',
      name: 'GitHub Code & Repositories',
      subtitle: 'Open-source repositories, READMEs, papers-with-code & snippet OSINT',
      group: ProviderTierGroup.keyless,
      requiresKey: false,
      envVarName: 'GITHUB_PAT',
      freeTierQuota: '10 req/min keyless · 30 req/min + code search with free PAT',
      signupUrl: 'https://github.com/settings/tokens',
      keyHint: 'Optional GitHub Fine-Grained PAT (github_pat_...)',
      setupInstructions:
          'Repository search works keyless out of the box. Paste a free read-only GitHub PAT to unlock exact Code Search & higher limits.',
      modalities: [
        SearchModality.description,
        SearchModality.exactText,
        SearchModality.document,
        SearchModality.pdf,
      ],
    ),

    // =========================================================================
    // GROUP B: FREE-TIER API KEY PROVIDERS (UNLOCKED IN PROVIDER VAULT)
    // =========================================================================
    ProviderCatalogEntry(
      id: 'gemini_planner',
      name: 'Google Gemini Vision & Detective Agent',
      subtitle: 'Powers multimodal picture identification (movies, shows, scenes, objects) & Reverse-Search Detective Agent reasoning',
      group: ProviderTierGroup.freeTierKeyed,
      requiresKey: true,
      envVarName: 'GEMINI_API_KEY',
      freeTierQuota: 'Free daily requests via Google AI Studio / Vertex Express',
      signupUrl: 'https://aistudio.google.com/app/apikey',
      keyHint: 'AIzaSy... or AQ....',
      setupInstructions:
          'Paste a Google AI Studio (`AIza...`) or Vertex Express (`AQ....`) API key to unlock Gemini 2.5 Flash Vision identification & Detective Agent verification.',
      modalities: [
        SearchModality.description,
        SearchModality.image,
        SearchModality.video,
      ],
    ),
    ProviderCatalogEntry(
      id: 'tavily',
      name: 'Tavily AI Search',
      subtitle: 'Deep-context research search engine built for natural-language detective queries',
      group: ProviderTierGroup.freeTierKeyed,
      requiresKey: true,
      envVarName: 'TAVILY_API_KEY',
      freeTierQuota: '1,000 free API credits/month (no credit card required)',
      signupUrl: 'https://app.tavily.com/home',
      keyHint: 'tvly-...',
      setupInstructions:
          'Create a free account at app.tavily.com -> copy your default `tvly-...` key from the dashboard.',
      modalities: [
        SearchModality.description,
        SearchModality.pdf,
        SearchModality.document,
        SearchModality.exactText,
      ],
    ),
    ProviderCatalogEntry(
      id: 'exa',
      name: 'Exa.ai Neural Search',
      subtitle: 'Embedding-based semantic search unmatched for vague descriptions & concepts',
      group: ProviderTierGroup.freeTierKeyed,
      requiresKey: true,
      envVarName: 'EXA_API_KEY',
      freeTierQuota: 'Free starter credits on signup (no card required)',
      signupUrl: 'https://dashboard.exa.ai/api-keys',
      keyHint: 'Exa API key UUID',
      setupInstructions:
          'Sign up at dashboard.exa.ai -> copy your free API key -> paste into Vault.',
      modalities: [
        SearchModality.description,
        SearchModality.pdf,
        SearchModality.document,
        SearchModality.exactText,
      ],
    ),
    ProviderCatalogEntry(
      id: 'serpapi_lens',
      name: 'SerpApi · Google Lens',
      subtitle: 'Reverse visual lookup (exact + visual matches) for scenes, objects, posters & landmarks',
      group: ProviderTierGroup.freeTierKeyed,
      requiresKey: true,
      envVarName: 'SERPAPI_KEY',
      freeTierQuota: '100–250 free searches/month on Free Plan',
      signupUrl: 'https://serpapi.com/manage-api-key',
      keyHint: 'SerpApi secret key (shared with Reverse Image & Yandex)',
      setupInstructions:
          'Register free at serpapi.com -> copy your private API key. Requires Ephemeral Image Relay ON (or image URL) for local photos.',
      modalities: [
        SearchModality.image,
        SearchModality.video,
      ],
    ),
    ProviderCatalogEntry(
      id: 'serpapi_reverse_image',
      name: 'SerpApi · Google Reverse Image',
      subtitle: 'Finds exact movie-still sites (IMDb, FilmGrab, Reddit), Knowledge Graph & Best Guess labels',
      group: ProviderTierGroup.freeTierKeyed,
      requiresKey: true,
      envVarName: 'SERPAPI_KEY',
      freeTierQuota: '100–250 free searches/month (shares SerpApi key)',
      signupUrl: 'https://serpapi.com/manage-api-key',
      keyHint: 'SerpApi secret key',
      setupInstructions:
          'Uses the same SerpApi key as Google Lens & Yandex. Requires Ephemeral Image Relay ON (or image URL) for local photos.',
      modalities: [
        SearchModality.image,
        SearchModality.video,
      ],
    ),
    ProviderCatalogEntry(
      id: 'serpapi_yandex',
      name: 'SerpApi · Yandex Reverse Image',
      subtitle: 'Industry-leading visual matcher for cropped photos, architecture & obscure edits',
      group: ProviderTierGroup.freeTierKeyed,
      requiresKey: true,
      envVarName: 'SERPAPI_KEY',
      freeTierQuota: '100–250 free searches/month (shares SerpApi key)',
      signupUrl: 'https://serpapi.com/manage-api-key',
      keyHint: 'SerpApi secret key',
      setupInstructions:
          'Uses the same SerpApi free key as Google Lens. Requires Ephemeral Image Relay ON (or image URL) for local photos.',
      modalities: [
        SearchModality.image,
        SearchModality.video,
      ],
    ),
    ProviderCatalogEntry(
      id: 'brave_search',
      name: 'Brave Independent Search',
      subtitle: 'Independent Web, Image & Video search index',
      group: ProviderTierGroup.freeTierKeyed,
      requiresKey: true,
      envVarName: 'BRAVE_API_KEY',
      freeTierQuota: '\$5/month recurring free API credits (~1,000 queries/mo)',
      signupUrl: 'https://api-dashboard.search.brave.com/',
      keyHint: 'BSA...',
      setupInstructions:
          'Sign up on Brave Search API Dashboard -> claim free credit tier -> generate API key.',
      modalities: [
        SearchModality.description,
        SearchModality.image,
        SearchModality.video,
        SearchModality.pdf,
        SearchModality.document,
        SearchModality.exactText,
      ],
    ),
    ProviderCatalogEntry(
      id: 'google_vision',
      name: 'Google Cloud Vision (Web Detection)',
      subtitle: 'Official public web image matching: full/partial visual matches & best-guess labels',
      group: ProviderTierGroup.freeTierKeyed,
      requiresKey: true,
      envVarName: 'GOOGLE_VISION_API_KEY',
      freeTierQuota: 'First 1,000 Web Detection units/month free',
      signupUrl: 'https://console.cloud.google.com/apis/library/vision.googleapis.com',
      keyHint: 'Google Cloud API key with Vision API enabled',
      setupInstructions:
          'Enable Cloud Vision API in Google Cloud Console -> Credentials -> Create API key. Sends base64 bytes directly (no relay required).',
      modalities: [
        SearchModality.image,
        SearchModality.video,
      ],
    ),
    ProviderCatalogEntry(
      id: 'tmdb',
      name: 'TMDB (Movie & TV Detective)',
      subtitle: 'Matches remembered film/TV titles, cast, keywords & plot clues',
      group: ProviderTierGroup.freeTierKeyed,
      requiresKey: true,
      envVarName: 'TMDB_API_KEY',
      freeTierQuota: '100% free developer API key (~40 req/sec)',
      signupUrl: 'https://www.themoviedb.org/settings/api',
      keyHint: 'TMDB v3 API Key or v4 Read Access Token',
      setupInstructions:
          'Create free account on themoviedb.org -> Settings -> API -> copy either v3 API Key or v4 Read Access Token.',
      modalities: [
        SearchModality.description,
        SearchModality.image,
        SearchModality.video,
        SearchModality.exactText,
      ],
    ),
    ProviderCatalogEntry(
      id: 'audd',
      name: 'AudD Audio Fingerprint',
      subtitle: 'Identifies songs, albums, timecodes & Apple/Spotify links from mic or audio clips',
      group: ProviderTierGroup.freeTierKeyed,
      requiresKey: true,
      envVarName: 'AUDD_API_KEY',
      freeTierQuota: '300 free audio recognition requests on trial token',
      signupUrl: 'https://dashboard.audd.io/',
      keyHint: 'AudD api_token',
      setupInstructions:
          'Sign in at dashboard.audd.io (or AudD Telegram bot) -> copy your free `api_token` -> paste here.',
      modalities: [
        SearchModality.audio,
        SearchModality.description,
      ],
    ),
    ProviderCatalogEntry(
      id: 'firecrawl',
      name: 'Firecrawl Deep Page Extractor',
      subtitle: 'Scrapes clean LLM-ready markdown & searches pages for OSINT URL verification',
      group: ProviderTierGroup.freeTierKeyed,
      requiresKey: true,
      envVarName: 'FIRECRAWL_API_KEY',
      freeTierQuota: '500 free credits on signup (no card required)',
      signupUrl: 'https://www.firecrawl.dev/app/api-keys',
      keyHint: 'fc-...',
      setupInstructions:
          'Sign up at firecrawl.dev -> API Keys -> copy your `fc-...` key.',
      modalities: [
        SearchModality.exactText,
        SearchModality.description,
      ],
    ),
  ];

  static ProviderCatalogEntry? byId(String id) {
    for (final entry in entries) {
      if (entry.id == id) return entry;
    }
    return null;
  }
}
