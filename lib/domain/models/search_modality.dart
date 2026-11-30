/// Supported search modalities across Idris.
enum SearchModality {
  description,
  image,
  video,
  pdf,
  document,
  audio,
  exactText;

  String get pillLabel {
    switch (this) {
      case SearchModality.description:
        return 'Describe It';
      case SearchModality.image:
        return 'Image';
      case SearchModality.video:
        return 'Video';
      case SearchModality.pdf:
      case SearchModality.document:
        return 'PDF / Doc';
      case SearchModality.audio:
        return 'Audio';
      case SearchModality.exactText:
        return 'Exact Text';
    }
  }

  String get inputHint {
    switch (this) {
      case SearchModality.description:
        return 'Describe anything from memory (e.g., "early 2010s sci-fi movie where a guy wakes up in a yellow room with a glowing cube", "MIT PDF about algae solar windows", "synth-pop video with neon roller skaters")...';
      case SearchModality.image:
        return 'Attach or capture an image below, or paste a direct image URL / optional visual clue...';
      case SearchModality.video:
        return 'Pick a video clip to extract & inspect keyframes, or add scene clues...';
      case SearchModality.pdf:
      case SearchModality.document:
        return 'Attach a .pdf, .docx, .txt, or .md file to extract DOIs/ISBNs/citations, or paste paper clues...';
      case SearchModality.audio:
        return 'Record a 10–15s microphone clip, attach audio (.mp3/.wav/.m4a), or type remembered lyrics/artist clues...';
      case SearchModality.exactText:
        return 'Paste an exact quote, code snippet, DOI (10.xxxx/...), ISBN, arXiv ID, or URL for archival & OSINT lookup...';
    }
  }
}

/// Search execution depth.
enum SearchDepth {
  fastSweep,
  deepDive;

  String get label =>
      this == SearchDepth.fastSweep ? 'Fast Sweep' : 'Deep Dive';

  String get subtitle => this == SearchDepth.fastSweep
      ? 'Top 6 fastest active engines'
      : 'All active engines + multi-angle fan-out';
}

/// High-level result categorization for Smart Filter Tabs.
enum ResultCategory {
  web,
  visualMedia,
  pdfPaper,
  discussion,
  archive,
  book,
  audioTrack,
  codeRepo;

  String get label {
    switch (this) {
      case ResultCategory.web:
        return 'Web';
      case ResultCategory.visualMedia:
        return 'Visual & Media';
      case ResultCategory.pdfPaper:
        return 'PDFs & Papers';
      case ResultCategory.discussion:
        return 'Discussions';
      case ResultCategory.archive:
        return 'Archives';
      case ResultCategory.book:
        return 'Books';
      case ResultCategory.audioTrack:
        return 'Audio';
      case ResultCategory.codeRepo:
        return 'Code';
    }
  }
}
