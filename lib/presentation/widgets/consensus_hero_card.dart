import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../domain/models/fused_result.dart';

class ConsensusHeroCard extends StatefulWidget {
  final FusedResult result;
  final int activeEngineTotal;

  const ConsensusHeroCard({
    super.key,
    required this.result,
    required this.activeEngineTotal,
  });

  @override
  State<ConsensusHeroCard> createState() => _ConsensusHeroCardState();
}

class _ConsensusHeroCardState extends State<ConsensusHeroCard> {
  bool _expandedWhy = false;

  @override
  Widget build(BuildContext context) {
    final r = widget.result;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isMultiConsensus = r.consensusCount >= 2 || r.isExactIdentifierMatch;
    final badgeColor =
        isMultiConsensus ? AppColors.signalEmerald : AppColors.electricCobalt;

    return Container(
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
        borderRadius: BorderRadius.circular(14),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top Consensus Meter Header
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isMultiConsensus
                          ? Icons.verified_rounded
                          : Icons.workspace_premium_outlined,
                      size: 15,
                      color: badgeColor,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'BEST MATCH · Verified by ${r.consensusCount}/${widget.activeEngineTotal > 0 ? widget.activeEngineTotal : r.consensusCount} engines',
                      style: AppTypography.mono(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: badgeColor,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: isDark
                      ? AppColors.darkSurfaceElevated
                      : AppColors.lightSurfaceElevated,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${r.confidenceScore.toStringAsFixed(0)}% Confidence',
                  style: AppTypography.mono(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: badgeColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Main Title + Optional Thumbnail
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (r.thumbnailUrl != null && r.thumbnailUrl!.startsWith('http'))
                Padding(
                  padding: const EdgeInsets.only(right: 14),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.network(
                      r.thumbnailUrl!,
                      width: 84,
                      height: 84,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                  ),
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    InkWell(
                      onTap: () => _openUrl(r.canonicalUrl),
                      child: Text(
                        r.title,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          height: 1.25,
                        ),
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      r.canonicalUrl,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.mono(
                        fontSize: 12,
                        color: AppColors.electricCobalt,
                      ),
                    ),
                    if (r.snippet.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        r.snippet,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // Matched By Engines & Clues
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final engineName in r.matchedByProviderNames)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.electricCobalt.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    engineName,
                    style: AppTypography.mono(
                      fontSize: 11,
                      color: AppColors.electricCobalt,
                    ),
                  ),
                ),
              for (final clue in r.matchedClues.take(5))
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.signalEmerald.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    '✓ $clue',
                    style: AppTypography.mono(
                      fontSize: 11,
                      color: AppColors.signalEmerald,
                    ),
                  ),
                ),
            ],
          ),

          const SizedBox(height: 12),

          // Action Row + Expandable "Why This Matched"
          Row(
            children: [
              FilledButton.icon(
                onPressed: () => _openUrl(r.canonicalUrl),
                icon: const Icon(Icons.open_in_new, size: 16),
                label: const Text('Open Source'),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  side: BorderSide.none,
                  backgroundColor: isDark
                      ? AppColors.darkSurfaceElevated
                      : AppColors.lightSurfaceElevated,
                ),
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: r.canonicalUrl));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Canonical URL copied')),
                  );
                },
                icon: const Icon(Icons.copy, size: 15),
                label: const Text('Copy URL'),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: () => setState(() => _expandedWhy = !_expandedWhy),
                icon: Icon(
                  _expandedWhy ? Icons.expand_less : Icons.expand_more,
                  size: 18,
                ),
                label: const Text('Why This Matched'),
              ),
            ],
          ),

          if (_expandedWhy && r.matchExplanations.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isDark
                    ? AppColors.darkSurfaceElevated
                    : AppColors.lightSurfaceElevated,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final line in r.matchExplanations)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 5),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('• '),
                          Expanded(
                            child: Text(
                              line,
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _openUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }
}
