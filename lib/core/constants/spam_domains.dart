/// Curated block/demotion list of low-signal scraper, SEO-farm, content-mill,
/// and mirror aggregator domains. ConsensusFusionEngine applies a heavy score
/// penalty to matches hosted on these domains so canonical primary sources win.
abstract final class SpamDomains {
  static const Set<String> demotedDomains = {
    'pinterest.com',
    'pinterest.co.uk',
    'pinterest.ca',
    'pinterest.de',
    'pinterest.fr',
    'pinimg.com',
    'chegg.com',
    'coursehero.com',
    'scribd.com',
    'studocu.com',
    'brainly.com',
    'slader.com',
    'dokumen.pub',
    'pdfcoffee.com',
    'vdoc.pub',
    'epdf.pub',
    'idoc.pub',
    '123dok.com',
    'issuu.com',
    'yumpu.com',
    'slideserve.com',
    'freepdf-books.com',
    'gitmemory.com',
    'programmersought.com',
    'codegrepper.com',
    'tutorialspoint.com',
    'w3schools.blog',
    'copyprogramming.com',
    'ThinBug.com',
    'thinbug.com',
    'iter01.com',
    'codetd.com',
    'buzzfeed.com',
    'boredpanda.com',
    '9gag.com',
    'ifunny.co',
    'memedroid.com',
    'wattpad.com',
    'weheartit.com',
    'wallpaperaccess.com',
    'wallpapercave.com',
    'wallpaperflare.com',
    'pxfuel.com',
    'peakpx.com',
    'pngtree.com',
    'cleanpng.com',
    'kindpng.com',
    'vhv.rs',
    'clipartmax.com',
  };

  /// Checks whether [domain] or any of its parent domains is in [demotedDomains].
  static bool isSpamOrMirrorDomain(String domain) {
    final clean = domain.trim().toLowerCase();
    if (clean.isEmpty) return false;
    if (demotedDomains.contains(clean)) return true;
    for (final blocked in demotedDomains) {
      if (clean.endsWith('.$blocked')) {
        return true;
      }
    }
    return false;
  }
}
