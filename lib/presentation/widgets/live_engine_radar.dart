import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../domain/models/provider_status.dart';

class LiveEngineRadar extends StatelessWidget {
  final Map<String, ProviderRunStatus> statuses;
  final bool isSearching;

  const LiveEngineRadar({
    super.key,
    required this.statuses,
    required this.isSearching,
  });

  @override
  Widget build(BuildContext context) {
    if (statuses.isEmpty) return const SizedBox.shrink();

    final sorted = statuses.values.toList()
      ..sort((a, b) {
        int rankState(EngineRunState s) {
          switch (s) {
            case EngineRunState.querying:
              return 0;
            case EngineRunState.completed:
              return 1;
            case EngineRunState.empty:
              return 2;
            case EngineRunState.timeout:
            case EngineRunState.rateLimited:
            case EngineRunState.error:
              return 3;
            case EngineRunState.skippedKeyNeeded:
              return 4;
            case EngineRunState.disabled:
            case EngineRunState.idle:
              return 5;
          }
        }

        return rankState(a.state).compareTo(rankState(b.state));
      });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              isSearching ? Icons.radar : Icons.verified_outlined,
              size: 15,
              color: isSearching
                  ? AppColors.electricCobalt
                  : AppColors.signalEmerald,
            ),
            const SizedBox(width: 6),
            Text(
              isSearching
                  ? 'LIVE ENGINE RADAR · STREAMING CONCURRENT FAN-OUT'
                  : 'ENGINE TELEMETRY SUMMARY',
              style: AppTypography.mono(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: isSearching
                    ? AppColors.electricCobalt
                    : AppColors.signalEmerald,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 34,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: sorted.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final s = sorted[index];
              return _RadarChip(status: s);
            },
          ),
        ),
      ],
    );
  }
}

class _RadarChip extends StatelessWidget {
  final ProviderRunStatus status;

  const _RadarChip({required this.status});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    Color accent;
    switch (status.state) {
      case EngineRunState.querying:
        accent = AppColors.electricCobalt;
        break;
      case EngineRunState.completed:
        accent = AppColors.signalEmerald;
        break;
      case EngineRunState.empty:
        accent = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
        break;
      case EngineRunState.timeout:
      case EngineRunState.rateLimited:
        accent = AppColors.warmAmber;
        break;
      case EngineRunState.error:
        accent = AppColors.crimson;
        break;
      case EngineRunState.skippedKeyNeeded:
      case EngineRunState.disabled:
      case EngineRunState.idle:
        accent = isDark ? AppColors.darkTextMuted : AppColors.lightTextMuted;
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: accent.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (status.state == EngineRunState.querying)
            SizedBox(
              width: 10,
              height: 10,
              child: CircularProgressIndicator(
                strokeWidth: 1.8,
                color: accent,
              ),
            )
          else
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: accent,
                shape: BoxShape.circle,
              ),
            ),
          const SizedBox(width: 7),
          Text(
            status.providerName,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(width: 6),
          Text(
            status.radarBadgeLabel,
            style: AppTypography.mono(
              fontSize: 11,
              color: accent,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
