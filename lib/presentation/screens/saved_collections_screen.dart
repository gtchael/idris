import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_colors.dart';
import '../state/history_controller.dart';
import '../state/search_controller.dart';

class SavedCollectionsScreen extends ConsumerWidget {
  const SavedCollectionsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final historyAsync = ref.watch(historyControllerProvider);
    final historyCtrl = ref.read(historyControllerProvider.notifier);
    final searchCtrl = ref.read(searchControllerProvider.notifier);

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            AppColors.lightBackground,
            Color(0xFFEDE7FF),
            Color(0xFFD8C9FF),
          ],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.notes_rounded, color: AppColors.deepIndigo, size: 26),
                    onPressed: () => Scaffold.of(context).openDrawer(),
                  ),
                  const Expanded(
                    child: Text(
                      'Saved Collections',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: AppColors.deepIndigo,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.add_circle_outline_rounded, color: AppColors.royalPurple, size: 26),
                    onPressed: () => _showCreateBoardDialog(context, historyCtrl),
                  ),
                ],
              ),
            ),
            Expanded(
              child: historyAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (err, _) => Center(child: Text('Error: $err')),
                data: (hState) {
                  final bookmarked = hState.sessions.where((s) => s.pinnedCollection != null).toList();

                  if (bookmarked.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.bookmark_border_rounded, size: 52, color: AppColors.electricPurple),
                            const SizedBox(height: 12),
                            const Text(
                              'No Bookmarked Searches Yet',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: AppColors.deepIndigo,
                              ),
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'Bookmark any search result or tap + to organize your saved findings here.',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 12.5, color: AppColors.lightTextSecondary),
                            ),
                            const SizedBox(height: 18),
                            ElevatedButton.icon(
                              onPressed: () => _showCreateBoardDialog(context, historyCtrl),
                              icon: const Icon(Icons.add, size: 18),
                              label: const Text('Create Collection'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.royalPurple,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  return GridView.builder(
                    padding: const EdgeInsets.fromLTRB(18, 6, 18, 110),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                      childAspectRatio: 0.72,
                    ),
                    itemCount: bookmarked.length,
                    itemBuilder: (context, index) {
                      final item = bookmarked[index];
                      final topResult = item.results.isNotEmpty ? item.results.first : null;
                      final thumbUrl = topResult?.thumbnailUrl;

                      return GestureDetector(
                        onTap: () {
                          searchCtrl.loadSession(item);
                          context.push('/results');
                        },
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: AppColors.lavenderBorder),
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.royalPurple.withValues(alpha: 0.06),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (thumbUrl != null && thumbUrl.isNotEmpty) ...[
                                Stack(
                                  children: [
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(12),
                                      child: Image.network(
                                        thumbUrl,
                                        height: 76,
                                        width: double.infinity,
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                                      ),
                                    ),
                                    Positioned(
                                      top: 6,
                                      right: 6,
                                      child: Container(
                                        padding: const EdgeInsets.all(4),
                                        decoration: BoxDecoration(
                                          color: Colors.white.withValues(alpha: 0.92),
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: const Icon(Icons.bookmark_rounded, size: 14, color: AppColors.royalPurple),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                              ],
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      (item.pinnedCollection ?? item.request.modality.pillLabel).toUpperCase(),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 9,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 0.5,
                                        color: AppColors.electricPurple,
                                      ),
                                    ),
                                  ),
                                  if (thumbUrl == null || thumbUrl.isEmpty)
                                    const Icon(Icons.bookmark_rounded, size: 15, color: AppColors.royalPurple),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                item.request.displaySummary,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.deepIndigo,
                                ),
                              ),
                              const SizedBox(height: 8),
                              if (topResult != null)
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: AppColors.softLavender,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    topResult.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.royalPurple,
                                    ),
                                  ),
                                ),
                              const Spacer(),
                              Text(
                                '${item.results.length} hits • ${DateFormat('MMM d').format(item.createdAt)}',
                                style: const TextStyle(fontSize: 10, color: AppColors.lightTextMuted),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showCreateBoardDialog(BuildContext context, HistoryController ctrl) async {
    final textCtrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New Collection'),
        content: TextField(
          controller: textCtrl,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Collection name...'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              ctrl.createCollection(textCtrl.text);
              Navigator.of(ctx).pop();
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
    textCtrl.dispose();
  }
}