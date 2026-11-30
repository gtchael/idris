import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../domain/models/extracted_artifact.dart';

/// Interactive Keyframe Picker Modal allowing single-frame inspection or
/// multi-frame batch reverse search selection for attached video clips.
class KeyframePickerModal extends StatelessWidget {
  final List<VideoKeyframe> keyframes;
  final ValueChanged<int> onToggleFrame;

  const KeyframePickerModal({
    super.key,
    required this.keyframes,
    required this.onToggleFrame,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.burst_mode_outlined,
                color: AppColors.electricCobalt,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Video Keyframe Inspector (${keyframes.length} Extracted)',
                  style: theme.textTheme.titleLarge,
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          Text(
            'Select 1 frame for focused lookup or multiple frames for Deep Dive batch reverse search across trace.moe, Cloud Vision & OCR.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 14),
          Flexible(
            child: GridView.builder(
              shrinkWrap: true,
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 220,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 1.15,
              ),
              itemCount: keyframes.length,
              itemBuilder: (context, idx) {
                final kf = keyframes[idx];
                return InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => onToggleFrame(kf.index),
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: kf.selected
                            ? AppColors.electricCobalt
                            : theme.dividerColor,
                        width: kf.selected ? 2 : 1,
                      ),
                    ),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.memory(
                            kf.bytes,
                            fit: BoxFit.cover,
                          ),
                        ),
                        Positioned(
                          top: 6,
                          left: 6,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black87,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              kf.formattedTimestamp,
                              style: AppTypography.mono(
                                fontSize: 11,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          top: 4,
                          right: 4,
                          child: Icon(
                            kf.selected
                                ? Icons.check_circle
                                : Icons.radio_button_unchecked,
                            color: kf.selected
                                ? AppColors.electricCobalt
                                : Colors.white70,
                          ),
                        ),
                        if (kf.ocrText != null && kf.ocrText!.isNotEmpty)
                          Positioned(
                            bottom: 0,
                            left: 0,
                            right: 0,
                            child: Container(
                              padding: const EdgeInsets.all(4),
                              color: Colors.black87,
                              child: Text(
                                'OCR: ${kf.ocrText}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.mono(
                                  fontSize: 10,
                                  color: AppColors.signalEmerald,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Done'),
            ),
          ),
        ],
      ),
    );
  }
}
