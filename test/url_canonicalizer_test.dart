import 'package:flutter_test/flutter_test.dart';
import 'package:idris/core/utils/url_canonicalizer.dart';

void main() {
  group('UrlCanonicalizer', () {
    test('strips www., m., tracking query params, fragments, and trailing slash', () {
      const messy =
          'http://www.Example.com/research/paper/?utm_source=reddit&b=2&fbclid=xyz123&a=1&gclid=abc#section-4';
      expect(
        UrlCanonicalizer.canonicalize(messy),
        equals('https://example.com/research/paper?a=1&b=2'),
      );
    });

    test('merges mobile and desktop URLs to identical canonical form', () {
      const mobile = 'https://m.wikipedia.org/wiki/Cube_(film)/?utm_medium=share';
      const desktop = 'http://www.wikipedia.org/wiki/Cube_(film)#Plot';
      expect(
        UrlCanonicalizer.canonicalize(mobile),
        equals(UrlCanonicalizer.canonicalize(desktop)),
      );
    });

    test('extracts clean domain without www or mobile prefix', () {
      expect(
        UrlCanonicalizer.extractDomain('https://www.arxiv.org/abs/1706.03762'),
        equals('arxiv.org'),
      );
    });
  });
}
