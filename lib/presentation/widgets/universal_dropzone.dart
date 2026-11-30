import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../domain/models/extracted_artifact.dart';
import '../../domain/models/search_modality.dart';

class UniversalDropzone extends StatefulWidget {
  final SearchModality modality;
  final String query;
  final ExtractedArtifact artifact;
  final bool isPreprocessing;
  final bool isRecordingAudio;
  final ValueChanged<String> onQueryChanged;
  final ValueChanged<ImageSource> onPickImage;
  final VoidCallback onCropImage;
  final VoidCallback onPickVideo;
  final VoidCallback onOpenKeyframeModal;
  final VoidCallback onPickDocument;
  final VoidCallback onToggleMicRecord;
  final VoidCallback onPickAudioFile;
  final VoidCallback onClearAttachment;
  final VoidCallback onSubmitSearch;

  const UniversalDropzone({
    super.key,
    required this.modality,
    required this.query,
    required this.artifact,
    required this.isPreprocessing,
    required this.isRecordingAudio,
    required this.onQueryChanged,
    required this.onPickImage,
    required this.onCropImage,
    required this.onPickVideo,
    required this.onOpenKeyframeModal,
    required this.onPickDocument,
    required this.onToggleMicRecord,
    required this.onPickAudioFile,
    required this.onClearAttachment,
    required this.onSubmitSearch,
  });

  @override
  State<UniversalDropzone> createState() => _UniversalDropzoneState();
}

class _UniversalDropzoneState extends State<UniversalDropzone> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.query);
  }

  @override
  void didUpdateWidget(covariant UniversalDropzone oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.query != _controller.text) {
      _controller.value = TextEditingValue(
        text: widget.query,
        selection: TextSelection.collapsed(offset: widget.query.length),
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final borderCol = isDark ? AppColors.darkBorder : AppColors.lightBorder;

    return Container(
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderCol),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _controller,
            minLines: 3,
            maxLines: 6,
            onChanged: widget.onQueryChanged,
            textInputAction: TextInputAction.newline,
            style: theme.textTheme.bodyLarge,
            decoration: InputDecoration(
              hintText: widget.modality.inputHint,
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 4,
                vertical: 4,
              ),
              suffixIcon: widget.query.isNotEmpty
                  ? IconButton(
                      tooltip: 'Clear text',
                      icon: const Icon(Icons.clear, size: 18),
                      onPressed: () {
                        _controller.clear();
                        widget.onQueryChanged('');
                      },
                    )
                  : null,
            ),
          ),
          if (widget.isPreprocessing) ...[
            const SizedBox(height: 8),
            const LinearProgressIndicator(minHeight: 2),
          ],
          if (widget.artifact.hasAnyAttachment) ...[
            const SizedBox(height: 10),
            _AttachmentPreviewBanner(
              artifact: widget.artifact,
              modality: widget.modality,
              onCropImage: widget.onCropImage,
              onOpenKeyframeModal: widget.onOpenKeyframeModal,
              onClear: widget.onClearAttachment,
            ),
          ],
          const SizedBox(height: 10),
          Divider(height: 1, color: borderCol),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (!kIsWeb)
                _QuickAttachChip(
                  icon: Icons.photo_camera_outlined,
                  label: 'Camera',
                  onTap: () => widget.onPickImage(ImageSource.camera),
                ),
              _QuickAttachChip(
                icon: Icons.photo_library_outlined,
                label: 'Gallery',
                onTap: () => widget.onPickImage(ImageSource.gallery),
              ),
              _QuickAttachChip(
                icon: Icons.video_library_outlined,
                label: 'Video',
                onTap: widget.onPickVideo,
              ),
              _QuickAttachChip(
                icon: Icons.description_outlined,
                label: 'PDF / Doc',
                onTap: widget.onPickDocument,
              ),
              _QuickAttachChip(
                icon: widget.isRecordingAudio
                    ? Icons.stop_circle_outlined
                    : Icons.mic_none_outlined,
                label: widget.isRecordingAudio ? 'Stop Mic' : 'Record Mic',
                accentColor:
                    widget.isRecordingAudio ? AppColors.crimson : null,
                onTap: widget.onToggleMicRecord,
              ),
              _QuickAttachChip(
                icon: Icons.audio_file_outlined,
                label: 'Audio File',
                onTap: widget.onPickAudioFile,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _QuickAttachChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? accentColor;

  const _QuickAttachChip({
    required this.icon,
    required this.label,
    required this.onTap,
    this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = accentColor ??
        (isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary);

    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: accentColor != null
              ? accentColor!.withValues(alpha: 0.14)
              : (isDark
                  ? AppColors.darkSurfaceElevated
                  : AppColors.lightSurfaceElevated),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: accentColor ??
                (isDark ? AppColors.darkBorder : AppColors.lightBorder),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: fg),
            const SizedBox(width: 5),
            Text(
              label,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: fg,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AttachmentPreviewBanner extends StatelessWidget {
  final ExtractedArtifact artifact;
  final SearchModality modality;
  final VoidCallback onCropImage;
  final VoidCallback onOpenKeyframeModal;
  final VoidCallback onClear;

  const _AttachmentPreviewBanner({
    required this.artifact,
    required this.modality,
    required this.onCropImage,
    required this.onOpenKeyframeModal,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: isDark
            ? AppColors.darkSurfaceElevated
            : AppColors.lightSurfaceElevated,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: AppColors.electricCobalt.withValues(alpha: 0.45),
        ),
      ),
      child: Row(
        children: [
          if (artifact.primaryBytes != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Image.memory(
                artifact.primaryBytes!,
                width: 52,
                height: 52,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const Icon(Icons.image_outlined),
              ),
            )
          else
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppColors.electricCobalt.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                modality == SearchModality.audio
                    ? Icons.graphic_eq
                    : Icons.description_outlined,
                color: AppColors.electricCobalt,
              ),
            ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  artifact.documentMetadata?.title ??
                      artifact.fileName ??
                      'Attached Media',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 3),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    if (artifact.perceptualHash != null)
                      Text(
                        'pHash:${artifact.perceptualHash!.substring(0, 8)}',
                        style: AppTypography.mono(
                          fontSize: 11,
                          color: AppColors.cyanInfo,
                        ),
                      ),
                    if (artifact.ocrText != null)
                      Text(
                        'OCR extracted',
                        style: AppTypography.mono(
                          fontSize: 11,
                          color: AppColors.signalEmerald,
                        ),
                      ),
                    if (artifact.keyframes.isNotEmpty)
                      Text(
                        '${artifact.keyframes.where((k) => k.selected).length}/${artifact.keyframes.length} keyframes selected',
                        style: AppTypography.mono(
                          fontSize: 11,
                          color: AppColors.electricCobalt,
                        ),
                      ),
                    if (artifact.documentMetadata != null &&
                        artifact.documentMetadata!.dois.isNotEmpty)
                      Text(
                        'DOI: ${artifact.documentMetadata!.dois.first}',
                        style: AppTypography.mono(
                          fontSize: 11,
                          color: AppColors.signalEmerald,
                        ),
                      ),
                    if (artifact.audioMetadata?.durationSeconds != null)
                      Text(
                        '${artifact.audioMetadata!.durationSeconds}s clip',
                        style: AppTypography.mono(fontSize: 11),
                      ),
                  ],
                ),
              ],
            ),
          ),
          if (!kIsWeb &&
              modality == SearchModality.image &&
              artifact.primaryFilePath != null)
            TextButton.icon(
              onPressed: onCropImage,
              icon: const Icon(Icons.crop, size: 16),
              label: const Text('Crop'),
            ),
          if (artifact.keyframes.isNotEmpty)
            TextButton.icon(
              onPressed: onOpenKeyframeModal,
              icon: const Icon(Icons.burst_mode_outlined, size: 16),
              label: const Text('Frames'),
            ),
          IconButton(
            tooltip: 'Remove attachment',
            onPressed: onClear,
            icon: const Icon(Icons.close, size: 18),
          ),
        ],
      ),
    );
  }
}
