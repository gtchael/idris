/// Canonicalizes URLs for accurate cross-engine deduplication and Reciprocal Rank Fusion.
abstract final class UrlCanonicalizer {
  static const Set<String> _trackingParams = {
    'fbclid',
    'gclid',
    'dclid',
    'msclkid',
    'yclid',
    'mc_cid',
    'mc_eid',
    'igshid',
    'si',
    'spm',
    'ref',
    'ref_src',
    'ref_url',
    'feature',
    '_hsenc',
    '_hsmi',
    'mkt_tok',
    'oly_anon_id',
    'oly_enc_id',
    'vero_conv',
    'vero_id',
    'wickedid',
  };

  /// Normalizes [rawUrl] by:
  /// - Upgrading `http` to `https` where standard
  /// - Lowercasing scheme and host
  /// - Stripping leading `www.` and `m.` host prefixes
  /// - Removing `utm_*` and known tracking query parameters
  /// - Sorting remaining query parameters deterministically
  /// - Removing URL fragments (`#...`)
  /// - Stripping trailing slashes on non-root paths
  static String canonicalize(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return '';

    Uri? uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasAuthority) {
      final withScheme = Uri.tryParse('https://$trimmed');
      if (withScheme != null && withScheme.hasAuthority) {
        uri = withScheme;
      } else {
        return trimmed;
      }
    }

    final scheme = (uri.scheme.toLowerCase() == 'http')
        ? 'https'
        : uri.scheme.toLowerCase();

    var host = uri.host.toLowerCase();
    if (host.startsWith('www.')) {
      host = host.substring(4);
    } else if (host.startsWith('m.')) {
      host = host.substring(2);
    } else if (host.startsWith('mobile.')) {
      host = host.substring(7);
    }

    var path = uri.path;
    if (path.isEmpty) {
      path = '';
    } else {
      path = path.replaceAll(RegExp(r'/+'), '/');
      if (path.length > 1 && path.endsWith('/')) {
        path = path.substring(0, path.length - 1);
      }
      if (path == '/') {
        path = '';
      }
    }

    final cleanParams = <String, List<String>>{};
    uri.queryParametersAll.forEach((key, values) {
      final lowerKey = key.toLowerCase();
      if (lowerKey.startsWith('utm_') || _trackingParams.contains(lowerKey)) {
        return;
      }
      cleanParams[key] = values;
    });

    final sortedKeys = cleanParams.keys.toList()..sort();
    final queryParts = <String>[];
    for (final key in sortedKeys) {
      final vals = List<String>.from(cleanParams[key]!)..sort();
      for (final val in vals) {
        if (val.isEmpty) {
          queryParts.add(Uri.encodeQueryComponent(key));
        } else {
          queryParts.add(
            '${Uri.encodeQueryComponent(key)}=${Uri.encodeQueryComponent(val)}',
          );
        }
      }
    }

    final portPart =
        (uri.hasPort && uri.port != 80 && uri.port != 443 && uri.port != 0)
            ? ':${uri.port}'
            : '';
    final queryPart = queryParts.isEmpty ? '' : '?${queryParts.join('&')}';

    return '$scheme://$host$portPart$path$queryPart';
  }

  /// Extracts clean canonical domain (without `www.` or `m.`).
  static String extractDomain(String rawUrl) {
    final canonical = canonicalize(rawUrl);
    final uri = Uri.tryParse(canonical);
    if (uri == null || uri.host.isEmpty) {
      return rawUrl;
    }
    return uri.host.toLowerCase();
  }
}
