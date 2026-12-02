import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// On-device encrypted API key vault (`flutter_secure_storage`) with automatic
/// `--dart-define` and local untracked `assets/local_config/keys.json` fallback.
class SecureVaultService {
  final FlutterSecureStorage _secureStorage;
  Map<String, String>? _localAssetKeys;
  bool _localAssetLoaded = false;

  SecureVaultService({FlutterSecureStorage? secureStorage})
      : _secureStorage = secureStorage ?? const FlutterSecureStorage();

  static const String _keyPrefix = 'idris_api_key_';
  static const String _enabledPrefix = 'idris_provider_enabled_';
  static const String _relayEnabledKey = 'idris_ephemeral_image_relay_enabled';
  static const String _imgbbKeyName = 'idris_api_key_imgbb';
  static const String _themeModeKey = 'idris_theme_mode';

  /// Compile-time TMDB credentials (pass via `--dart-define-from-file=dart_defines.json`).
  static const String defaultTmdbApiKey = String.fromEnvironment('TMDB_API_KEY');
  static const String defaultTmdbReadAccessToken =
      String.fromEnvironment('TMDB_READ_ACCESS_TOKEN');

  /// Compile-time `--dart-define` fallbacks for local development (`dart_defines.json`).
  static const Map<String, String> _dartDefineKeys = {
    'openverse': String.fromEnvironment('OPENVERSE_TOKEN'),
    'trace_moe': String.fromEnvironment('TRACE_MOE_API_KEY'),
    'openalex': String.fromEnvironment('OPENALEX_EMAIL'),
    'serpapi_lens': String.fromEnvironment('SERPAPI_KEY'),
    'serpapi_reverse_image': String.fromEnvironment('SERPAPI_KEY'),
    'serpapi_yandex': String.fromEnvironment('SERPAPI_KEY'),
    'tavily': String.fromEnvironment('TAVILY_API_KEY'),
    'exa': String.fromEnvironment('EXA_API_KEY'),
    'brave_search': String.fromEnvironment('BRAVE_API_KEY'),
    'google_vision': String.fromEnvironment('GOOGLE_VISION_API_KEY'),
    'tmdb': String.fromEnvironment(
      'TMDB_READ_ACCESS_TOKEN',
      defaultValue: String.fromEnvironment('TMDB_API_KEY'),
    ),
    'audd': String.fromEnvironment('AUDD_API_KEY'),
    'github_search': String.fromEnvironment('GITHUB_PAT'),
    'firecrawl': String.fromEnvironment('FIRECRAWL_API_KEY'),
    'gemini_planner': String.fromEnvironment('GEMINI_API_KEY'),
    'imgbb': String.fromEnvironment('IMGBB_API_KEY'),
  };

  Future<Map<String, String>> _loadLocalAssetKeys() async {
    if (_localAssetLoaded) return _localAssetKeys ?? const {};
    _localAssetLoaded = true;
    try {
      final raw = await rootBundle.loadString('assets/local_config/keys.json');
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const {};
      String pick(String envKey) => (decoded[envKey]?.toString() ?? '').trim();
      final tmdbToken = pick('TMDB_READ_ACCESS_TOKEN');
      final tmdbKey = pick('TMDB_API_KEY');
      final serpKey = pick('SERPAPI_KEY');

      _localAssetKeys = {
        'openverse': pick('OPENVERSE_TOKEN'),
        'trace_moe': pick('TRACE_MOE_API_KEY'),
        'openalex': pick('OPENALEX_EMAIL'),
        'serpapi_lens': serpKey,
        'serpapi_reverse_image': serpKey,
        'serpapi_yandex': serpKey,
        'tavily': pick('TAVILY_API_KEY'),
        'exa': pick('EXA_API_KEY'),
        'brave_search': pick('BRAVE_API_KEY'),
        'google_vision': pick('GOOGLE_VISION_API_KEY'),
        'tmdb': tmdbToken.isNotEmpty ? tmdbToken : tmdbKey,
        'audd': pick('AUDD_API_KEY'),
        'github_search': pick('GITHUB_PAT'),
        'firecrawl': pick('FIRECRAWL_API_KEY'),
        'gemini_planner': pick('GEMINI_API_KEY'),
        'imgbb': pick('IMGBB_API_KEY'),
      };
    } catch (_) {
      _localAssetKeys = const {};
    }
    return _localAssetKeys ?? const {};
  }

  Future<String?> getApiKey(String providerId) async {
    try {
      final stored = await _secureStorage.read(key: '$_keyPrefix$providerId');
      if (stored != null && stored.trim().isNotEmpty) {
        return stored.trim();
      }
      // Share SerpApi key across Google Lens, Reverse Image, and Yandex
      const serpIds = {'serpapi_lens', 'serpapi_reverse_image', 'serpapi_yandex'};
      if (serpIds.contains(providerId)) {
        for (final altId in serpIds) {
          if (altId == providerId) continue;
          final alt = await _secureStorage.read(key: '$_keyPrefix$altId');
          if (alt != null && alt.trim().isNotEmpty) return alt.trim();
        }
      }
    } catch (_) {}

    final envVal = _dartDefineKeys[providerId];
    if (envVal != null && envVal.trim().isNotEmpty) {
      return envVal.trim();
    }

    final localKeys = await _loadLocalAssetKeys();
    final localVal = localKeys[providerId];
    if (localVal != null && localVal.trim().isNotEmpty) {
      return localVal.trim();
    }
    return null;
  }

  Future<Map<String, String>> getAllApiKeys(Iterable<String> providerIds) async {
    final result = <String, String>{};
    for (final id in providerIds) {
      final val = await getApiKey(id);
      if (val != null && val.isNotEmpty) {
        result[id] = val;
      }
    }
    return result;
  }

  Future<void> setApiKey(String providerId, String? value) async {
    final clean = value?.trim() ?? '';
    try {
      if (clean.isEmpty) {
        await _secureStorage.delete(key: '$_keyPrefix$providerId');
      } else {
        await _secureStorage.write(key: '$_keyPrefix$providerId', value: clean);
      }
    } catch (_) {}
  }

  Future<String?> getImgbbKey() async {
    try {
      final val = await _secureStorage.read(key: _imgbbKeyName);
      if (val != null && val.trim().isNotEmpty) return val.trim();
    } catch (_) {}
    final env = _dartDefineKeys['imgbb'];
    return (env != null && env.isNotEmpty) ? env : null;
  }

  Future<void> setImgbbKey(String? key) async {
    try {
      final clean = key?.trim() ?? '';
      if (clean.isEmpty) {
        await _secureStorage.delete(key: _imgbbKeyName);
      } else {
        await _secureStorage.write(key: _imgbbKeyName, value: clean);
      }
    } catch (_) {}
  }

  Future<bool> isProviderEnabled(String providerId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool('$_enabledPrefix$providerId') ?? true;
  }

  Future<Map<String, bool>> getAllEnabledStates(
    Iterable<String> providerIds,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final map = <String, bool>{};
    for (final id in providerIds) {
      map[id] = prefs.getBool('$_enabledPrefix$id') ?? true;
    }
    return map;
  }

  Future<void> setProviderEnabled(String providerId, bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('$_enabledPrefix$providerId', enabled);
  }

  Future<bool> isEphemeralRelayEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_relayEnabledKey) ?? true;
  }

  Future<void> setEphemeralRelayEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_relayEnabledKey, enabled);
  }

  Future<ThemeMode> getThemeMode() async {
    final prefs = await SharedPreferences.getInstance();
    final name = prefs.getString(_themeModeKey);
    if (name == 'light') return ThemeMode.light;
    if (name == 'system') return ThemeMode.system;
    return ThemeMode.dark;
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_themeModeKey, mode.name);
  }
}
