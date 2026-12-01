# IDRIS — Deep-Dive Universal Reverse Search & Description-to-Match Engine

Idris is a privacy-first, zero-login multimodal reverse search and natural-language detective workstation built with Flutter, Riverpod, Dio, GoRouter, SQLite (`sqflite`), and `flutter_secure_storage`.

## Highlights
- **Zero Login / Zero Cloud Lock-In:** Launches directly into the OmniSearch workspace. All history, evidence collections, perceptual hash caches, and encrypted API keys stay strictly on-device.
- **Describe-to-Find Detective Engine:** Deconstructs vague human memories into intent-routed dork queries, semantic queries, and weighted clue tokens using Google Gemini AI Studio (when configured) or the built-in zero-config pure-Dart Heuristic NLP engine.
- **Local Multimodal Preprocessors:**
  - **Images:** Interactive crop (`UCrop`), EXIF metadata, 64-bit `pHash` perceptual fingerprint, SHA-1/SHA-256 hashes, and on-device ML Kit OCR.
  - **Video:** Native multi-keyframe extraction, perceptual frame deduplication, interactive frame picker, and frame OCR.
  - **PDFs & Documents:** Local `.pdf`, `.docx`, `.txt`, and `.md` parsing with automatic DOI, ISBN, arXiv ID, and citation phrase extraction.
  - **Audio:** 10–15s microphone recording (`record`) and audio file fingerprinting.
  - **Exact Text / OSINT:** URL Wayback CDX history, code snippet detection, and scholarly/book identifier resolution.
- **29 Integrated Search Engines & Planners:** 14 keyless zero-setup engines active immediately on first launch + 15 free-tier API engines unlockable inside the in-app **Provider Vault** (or via `--dart-define`).
- **Consensus Fusion Engine:** URL & DOI canonicalization, Reciprocal Rank Fusion (RRF), cross-engine consensus boosts, spam/mirror domain demotion, and BM25 + Jaccard clue-verification explanations.

## Local Provider API Keys (`dart_defines.json`)
To pre-load free-tier provider API keys without committing secrets to Git:

1. Copy `dart_defines.example.json` to `dart_defines.json` (gitignored).
2. Fill in your provider keys in `dart_defines.json`.
3. Run or build with `--dart-define-from-file`:
   ```bash
   flutter run --dart-define-from-file=dart_defines.json
   flutter build apk --dart-define-from-file=dart_defines.json
   ```
Keys entered in the in-app **Provider Vault** override compile-time defaults.
