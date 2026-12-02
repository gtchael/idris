import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../domain/models/extracted_artifact.dart';
import '../../domain/models/search_request.dart';

/// Forensic Artifact Drawer / Inspector Sheet displaying all pre-search
/// local intelligence: pHash, SHA-256/SHA-1, EXIF, OCR text, PDF DOIs/ISBNs,
/// keyframes, and Describe-to-Find query expansion angles.
class ArtifactInspectorSheet extends StatelessWidget {
  final SearchRequest request;

  const ArtifactInspectorSheet({
    super.key,
    required this.request,
  });

  @override
  Widget build(BuildContext context) {
    final a = request.artifact;
    final theme = Theme.of(context);

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.72,
      minChildSize: 0.4,
      maxChildSize: 0.94,
      builder: (context, scrollController) {
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          child: ListView(
            controller: scrollController,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.biotech_outlined,
                    color: AppColors.cyanInfo,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Forensic Pre-Search Artifact Inspector',
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const Divider(height: 20),

              // 1. Cryptographic & Perceptual Hashes
              if (a.perceptualHash != null ||
                  a.sha256Hex != null ||
                  a.sha1Hex != null) ...[
                _SectionHeader('Cryptographic & Perceptual Fingerprints'),
                if (a.perceptualHash != null)
                  _MonoKeyValueRow('pHash (64-bit DCT)', a.perceptualHash!),
                if (a.sha1Hex != null)
                  _MonoKeyValueRow('SHA-1 (Media Exact)', a.sha1Hex!),
                if (a.sha256Hex != null)
                  _MonoKeyValueRow('SHA-256', a.sha256Hex!),
                if (a.relayedImageUrl != null)
                  _MonoKeyValueRow('Ephemeral Relay URL', a.relayedImageUrl!),
                const SizedBox(height: 16),
              ],

              // 2. Describe-to-Find Search Plan
              if (a.searchPlan != null) ...[
                _SectionHeader(
                  'Describe-to-Find Deconstruction (${a.searchPlan!.plannerEngine})',
                ),
                _MonoKeyValueRow(
                  'Detected Intent',
                  a.searchPlan!.intentDisplayLabel,
                ),
                if (a.searchPlan!.interpretedMeaning != null &&
                    a.searchPlan!.interpretedMeaning!.isNotEmpty)
                  _MonoKeyValueRow(
                    'Understood Meaning',
                    a.searchPlan!.interpretedMeaning!,
                  ),
                if (a.searchPlan!.candidateNames.isNotEmpty)
                  _MonoKeyValueRow(
                    'Agent Candidates',
                    a.searchPlan!.candidateNames.join(', '),
                  ),
                _MonoKeyValueRow(
                  'Semantic Query',
                  a.searchPlan!.semanticQuery,
                ),
                const SizedBox(height: 8),
                Text('Expanded Dork Queries:', style: theme.textTheme.labelLarge),
                const SizedBox(height: 4),
                for (final q in a.searchPlan!.exactDorkQueries)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: SelectableText(
                      '→ $q',
                      style: AppTypography.mono(
                        fontSize: 11.5,
                        color: AppColors.electricCobalt,
                      ),
                    ),
                  ),
                if (a.searchPlan!.clueTokens.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final clue in a.searchPlan!.clueTokens)
                        Chip(
                          visualDensity: VisualDensity.compact,
                          side: BorderSide.none,
                          label: Text(clue),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 16),
              ],

              // 3. EXIF Metadata
              if (a.exifData.isNotEmpty) ...[
                _SectionHeader('Local EXIF Camera & GPS Metadata'),
                for (final entry in a.exifData.entries)
                  _MonoKeyValueRow(entry.key, entry.value),
                const SizedBox(height: 16),
              ],

              // 4. On-Device OCR Text
              if (a.ocrText != null && a.ocrText!.trim().isNotEmpty) ...[
                Row(
                  children: [
                    const Expanded(
                      child: _SectionHeader('On-Device OCR Lifted Text'),
                    ),
                    TextButton.icon(
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: a.ocrText!));
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('OCR text copied')),
                        );
                      },
                      icon: const Icon(Icons.copy, size: 14),
                      label: const Text('Copy OCR'),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: theme.brightness == Brightness.dark
                        ? AppColors.darkSurfaceElevated
                        : AppColors.lightSurfaceElevated,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: SelectableText(
                    a.ocrText!,
                    style: AppTypography.mono(fontSize: 12),
                  ),
                ),
                const SizedBox(height: 16),
              ],

              // 5. Document Metadata (PDF / DOCX / MD)
              if (a.documentMetadata != null) ...[
                const _SectionHeader('Extracted Document Intelligence'),
                _buildDocSection(context, a.documentMetadata!),
                const SizedBox(height: 16),
              ],

              // 6. OSINT Text Detections
              if (a.textOsint != null) ...[
                _SectionHeader('Exact Text & OSINT Detections'),
                _MonoKeyValueRow(
                  'Code Snippet Heuristic',
                  a.textOsint!.isCodeSnippet ? 'Yes' : 'No',
                ),
                if (a.textOsint!.detectedUrls.isNotEmpty)
                  _MonoKeyValueRow(
                    'URLs',
                    a.textOsint!.detectedUrls.join('\n'),
                  ),
                if (a.textOsint!.dois.isNotEmpty)
                  _MonoKeyValueRow('DOIs', a.textOsint!.dois.join(', ')),
                if (a.textOsint!.isbns.isNotEmpty)
                  _MonoKeyValueRow('ISBNs', a.textOsint!.isbns.join(', ')),
                if (a.textOsint!.arxivIds.isNotEmpty)
                  _MonoKeyValueRow(
                    'arXiv IDs',
                    a.textOsint!.arxivIds.join(', '),
                  ),
              ],

              // 7. Expanded Fan-Out Queries
              _SectionHeader('Dispatched Query Fan-Out'),
              for (final q in request.expandedQueries)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    '• $q',
                    style: AppTypography.mono(fontSize: 11.5),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDocSection(BuildContext context, DocumentMetadata doc) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (doc.title != null) _MonoKeyValueRow('Title', doc.title!),
        if (doc.author != null) _MonoKeyValueRow('Author', doc.author!),
        if (doc.creationDate != null)
          _MonoKeyValueRow('Created', doc.creationDate!),
        if (doc.pageCount != null)
          _MonoKeyValueRow('Pages', '${doc.pageCount}'),
        if (doc.dois.isNotEmpty)
          _MonoKeyValueRow('DOIs', doc.dois.join(', ')),
        if (doc.isbns.isNotEmpty)
          _MonoKeyValueRow('ISBNs', doc.isbns.join(', ')),
        if (doc.arxivIds.isNotEmpty)
          _MonoKeyValueRow('arXiv IDs', doc.arxivIds.join(', ')),
        if (doc.distinctiveSentences.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            'Distinctive Citation Phrases:',
            style: Theme.of(context).textTheme.labelLarge,
          ),
          for (final s in doc.distinctiveSentences)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '"$s"',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
        ],
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String text;
  const _SectionHeader(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text.toUpperCase(),
        style: AppTypography.mono(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: AppColors.cyanInfo,
        ),
      ),
    );
  }
}

class _MonoKeyValueRow extends StatelessWidget {
  final String label;
  final String value;

  const _MonoKeyValueRow(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 145,
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: AppTypography.mono(fontSize: 11.5),
            ),
          ),
        ],
      ),
    );
  }
}
