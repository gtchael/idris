import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../domain/models/search_modality.dart';

class ModalityPillBar extends StatelessWidget {
  final SearchModality selected;
  final ValueChanged<SearchModality> onSelected;

  const ModalityPillBar({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  static const List<(SearchModality, IconData, String)> _items = [
    (SearchModality.description, Icons.psychology_alt_outlined, 'Describe It'),
    (SearchModality.image, Icons.image_search_outlined, 'Image'),
    (SearchModality.video, Icons.movie_filter_outlined, 'Video'),
    (SearchModality.pdf, Icons.picture_as_pdf_outlined, 'PDF / Doc'),
    (SearchModality.audio, Icons.graphic_eq_outlined, 'Audio'),
    (SearchModality.exactText, Icons.terminal_outlined, 'Exact Text'),
  ];

  bool _isMatch(SearchModality pillModality) {
    if (pillModality == SearchModality.pdf &&
        (selected == SearchModality.pdf ||
            selected == SearchModality.document)) {
      return true;
    }
    return selected == pillModality;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final (modality, icon, label) in _items)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: _ModalityPill(
                label: label,
                icon: icon,
                isSelected: _isMatch(modality),
                isDark: isDark,
                onTap: () => onSelected(modality),
              ),
            ),
        ],
      ),
    );
  }
}

class _ModalityPill extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool isSelected;
  final bool isDark;
  final VoidCallback onTap;

  const _ModalityPill({
    required this.label,
    required this.icon,
    required this.isSelected,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bgColor = isSelected
        ? AppColors.electricCobalt
        : (isDark ? AppColors.darkSurface : AppColors.lightSurface);
    final borderColor = isSelected
        ? AppColors.electricCobalt
        : (isDark ? AppColors.darkBorder : AppColors.lightBorder);
    final fgColor = isSelected
        ? Colors.white
        : (isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary);

    return Material(
      color: bgColor,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: borderColor),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 17, color: fgColor),
              const SizedBox(width: 7),
              Text(
                label,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: fgColor,
                      fontWeight:
                          isSelected ? FontWeight.w700 : FontWeight.w600,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
