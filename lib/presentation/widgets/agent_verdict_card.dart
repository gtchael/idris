import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../domain/models/agent_report.dart';

/// Displays the live thinking trace, understood intent, candidate leads,
/// grounded Detective Verdict, and 1-tap follow-up angles from the Search Agent.
class AgentVerdictCard extends StatefulWidget {
  final AgentReport report;
  final ValueChanged<String>? onRunFollowUp;
  final VoidCallback? onSearchFileOnly;
  final VoidCallback? onSearchTextOnly;

  const AgentVerdictCard({
    super.key,
    required this.report,
    this.onRunFollowUp,
    this.onSearchFileOnly,
    this.onSearchTextOnly,
  });

  @override
  State<AgentVerdictCard> createState() => _AgentVerdictCardState();
}

class _AgentVerdictCardState extends State<AgentVerdictCard> {
  bool _showTrace = false;

  @override
  Widget build(BuildContext context) {
    final r = widget.report;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final cardBg = isDark ? const Color(0xFF1A1430) : Colors.white;
    final elevatedBg =
        isDark ? const Color(0xFF251D42) : AppColors.softLavender;
    final textPrimary = isDark ? Colors.white : AppColors.deepIndigo;
    final textSecondary =
        isDark ? const Color(0xFFB8AEE0) : AppColors.lightTextSecondary;
    final accentPurple =
        isDark ? const Color(0xFFA78BFA) : AppColors.royalPurple;

    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: AppColors.royalPurple.withValues(alpha: isDark ? 0.2 : 0.09),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Row
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: accentPurple.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (r.isThinking)
                      SizedBox(
                        width: 12,
                        height: 12,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: accentPurple,
                        ),
                      )
                    else
                      Icon(
                        Icons.psychology_rounded,
                        size: 15,
                        color: accentPurple,
                      ),
                    const SizedBox(width: 6),
                    Text(
                      'DETECTIVE AGENT',
                      style: AppTypography.mono(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: accentPurple,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: elevatedBg,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  r.usedAiAgent ? 'Gemini AI' : 'Keyless Heuristic',
                  style: AppTypography.mono(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: r.usedAiAgent
                        ? AppColors.signalEmerald
                        : textSecondary,
                  ),
                ),
              ),
              if (r.totalRounds > 1)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.cyanInfo.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${r.totalRounds} Rounds',
                    style: AppTypography.mono(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.cyanInfo,
                    ),
                  ),
                ),
            ],
          ),

          if (r.hasInputConflict) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.warmAmber.withValues(alpha: isDark ? 0.16 : 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.warning_amber_rounded,
                        size: 16,
                        color: AppColors.warmAmber,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'INPUT MISMATCH: FILE VS. TEXT PROMPT',
                          style: AppTypography.mono(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.warmAmber,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (r.conflictSummary != null &&
                      r.conflictSummary!.trim().isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      r.conflictSummary!,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.35,
                        fontWeight: FontWeight.w600,
                        color: textPrimary,
                      ),
                    ),
                  ],
                  if (r.fileEntitySummary != null &&
                      r.fileEntitySummary!.trim().isNotEmpty) ...[
                    const SizedBox(height: 5),
                    Text(
                      'Attached file: ${r.fileEntitySummary}',
                      style: TextStyle(fontSize: 11.5, color: textSecondary),
                    ),
                  ],
                  if (r.textQuerySummary != null &&
                      r.textQuerySummary!.trim().isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      'Typed text: "${r.textQuerySummary}"',
                      style: TextStyle(fontSize: 11.5, color: textSecondary),
                    ),
                  ],
                  if (widget.onSearchFileOnly != null ||
                      widget.onSearchTextOnly != null) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        if (widget.onSearchFileOnly != null)
                          GestureDetector(
                            onTap: widget.onSearchFileOnly,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.royalPurple,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: const Text(
                                'Search File Only',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        if (widget.onSearchTextOnly != null)
                          GestureDetector(
                            onTap: widget.onSearchTextOnly,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: cardBg,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Text(
                                'Search Text Only',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: textPrimary,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],

          if (r.statusMessage != null && r.isThinking) ...[
            const SizedBox(height: 10),
            Text(
              r.statusMessage!,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.electricCobalt,
              ),
            ),
          ],

          if (r.understoodIntent.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              'UNDERSTOOD INTENT',
              style: AppTypography.mono(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: textSecondary,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              r.understoodIntent,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.35,
                color: textPrimary,
              ),
            ),
          ],

          // Final Grounded Verdict
          if (r.directAnswer != null && r.directAnswer!.trim().isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.signalEmerald.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.auto_awesome_rounded,
                        size: 15,
                        color: AppColors.signalEmerald,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'AGENT VERDICT',
                        style: AppTypography.mono(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.signalEmerald,
                        ),
                      ),
                      const Spacer(),
                      if (r.answerConfidence > 0)
                        Text(
                          '${(r.answerConfidence * 100).round()}% match',
                          style: AppTypography.mono(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.signalEmerald,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    r.directAnswer!,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                      color: textPrimary,
                    ),
                  ),
                  if (r.answerExplanation != null &&
                      r.answerExplanation!.trim().isNotEmpty) ...[
                    const SizedBox(height: 5),
                    Text(
                      r.answerExplanation!,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.35,
                        color: textSecondary,
                      ),
                    ),
                  ],
                  if (r.primaryVerifiedUrl != null) ...[
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          backgroundColor:
                              AppColors.signalEmerald.withValues(alpha: 0.14),
                          foregroundColor: AppColors.signalEmerald,
                          side: BorderSide.none,
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: () => _openUrl(r.primaryVerifiedUrl!),
                        icon: const Icon(Icons.open_in_new_rounded, size: 14),
                        label: const Text('Open Verified Source'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],

          // Candidate Hypotheses Chips
          if (r.candidates.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              'CANDIDATE LEADS TESTED',
              style: AppTypography.mono(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: textSecondary,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final cand in r.candidates.take(5))
                  GestureDetector(
                    onTap: () {
                      if (cand.verifiedUrl != null) {
                        _openUrl(cand.verifiedUrl!);
                      } else {
                        widget.onRunFollowUp?.call(cand.name);
                      }
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: cand.verifiedBySearch
                            ? AppColors.signalEmerald.withValues(alpha: 0.14)
                            : elevatedBg,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            cand.verifiedBySearch
                                ? Icons.verified_rounded
                                : Icons.lightbulb_outline_rounded,
                            size: 13,
                            color: cand.verifiedBySearch
                                ? AppColors.signalEmerald
                                : accentPurple,
                          ),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              '${cand.name} · ${cand.kind}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ],

          // Follow-up Angle Chips
          if (!r.isThinking &&
              r.followUpSuggestions.isNotEmpty &&
              widget.onRunFollowUp != null) ...[
            const SizedBox(height: 12),
            Text(
              'TRY ANOTHER ANGLE',
              style: AppTypography.mono(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: textSecondary,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final suggestion in r.followUpSuggestions)
                  ActionChip(
                    avatar: Icon(
                      Icons.travel_explore_rounded,
                      size: 14,
                      color: accentPurple,
                    ),
                    label: Text(
                      suggestion,
                      style: TextStyle(fontSize: 11.5, color: textPrimary),
                    ),
                    backgroundColor: elevatedBg,
                    side: BorderSide.none,
                    onPressed: () => widget.onRunFollowUp!(suggestion),
                  ),
              ],
            ),
          ],

          // Footer: Trace Toggle + Optional Gemini Vault Hint
          const SizedBox(height: 8),
          Row(
            children: [
              if (r.traceSteps.isNotEmpty)
                TextButton.icon(
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                    foregroundColor: accentPurple,
                  ),
                  onPressed: () => setState(() => _showTrace = !_showTrace),
                  icon: Icon(
                    _showTrace ? Icons.expand_less : Icons.expand_more,
                    size: 17,
                  ),
                  label: Text(
                    'Reasoning Trace (${r.traceSteps.length} steps)',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              const Spacer(),
              if (!r.usedAiAgent && !r.isThinking)
                TextButton(
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                    foregroundColor: accentPurple,
                  ),
                  onPressed: () => context.push('/providers'),
                  child: const Text(
                    'Add Gemini Key →',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),

          if (_showTrace && r.traceSteps.isNotEmpty) ...[
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: elevatedBg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (int i = 0; i < r.traceSteps.length; i++) ...[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 18,
                          height: 18,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: accentPurple.withValues(alpha: 0.2),
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            '${i + 1}',
                            style: AppTypography.mono(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: accentPurple,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      r.traceSteps[i].title,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: textPrimary,
                                      ),
                                    ),
                                  ),
                                  if (r.traceSteps[i].durationMs > 0)
                                    Text(
                                      '${r.traceSteps[i].durationMs}ms',
                                      style: AppTypography.mono(
                                        fontSize: 10,
                                        color: textSecondary,
                                      ),
                                    ),
                                ],
                              ),
                              if (r.traceSteps[i].detail.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  r.traceSteps[i].detail,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: textSecondary,
                                  ),
                                ),
                              ],
                              if (r.traceSteps[i].queries.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                for (final q in r.traceSteps[i].queries)
                                  Text(
                                    '→ $q',
                                    style: AppTypography.mono(
                                      fontSize: 10.5,
                                      color: AppColors.electricCobalt,
                                    ),
                                  ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (i < r.traceSteps.length - 1)
                      const SizedBox(height: 8),
                  ],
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
