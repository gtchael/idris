import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_colors.dart';
import '../state/history_controller.dart';
import '../state/search_controller.dart';

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  String _selectedTab = 'All';
  String _searchQuery = '';

  @override
  Widget build(BuildContext context) {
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
            Color(0xFFD5C5FF),
          ],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.notes_rounded, color: AppColors.deepIndigo, size: 26),
                    onPressed: () => Scaffold.of(context).openDrawer(),
                  ),
                  const Expanded(
                    child: Text(
                      'History',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: AppColors.deepIndigo,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.filter_list_rounded, color: AppColors.deepIndigo, size: 24),
                    onPressed: () => historyCtrl.clearHistory(keepPinned: true),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: const Color(0xFFE7E0FA),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Row(
                  children: ['All', 'Images', 'Files', 'Links'].map((tab) {
                    final active = _selectedTab == tab;
                    return Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() => _selectedTab = tab),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          decoration: BoxDecoration(
                            color: active ? AppColors.royalPurple : Colors.transparent,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            tab,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: active ? Colors.white : AppColors.deepIndigo,
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Container(
                height: 46,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.lavenderBorder),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.search_rounded, color: AppColors.lightTextMuted, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        onChanged: (v) => setState(() => _searchQuery = v.toLowerCase()),
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppColors.deepIndigo,
                        ),
                        decoration: const InputDecoration(
                          hintText: 'Search within history...',
                          hintStyle: TextStyle(fontSize: 13, color: AppColors.lightTextMuted),
                          filled: false,
                          fillColor: Colors.transparent,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: EdgeInsets.zero,
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Expanded(
              child: historyAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (err, _) => Center(child: Text('Error: $err')),
                data: (hState) {
                  final filtered = hState.filteredSessions.where((s) {
                    final label = s.request.modality.pillLabel.toLowerCase();
                    if (_selectedTab == 'Images' && !label.contains('image')) return false;
                    if (_selectedTab == 'Files' && !label.contains('doc') && !label.contains('audio') && !label.contains('video')) return false;
                    if (_selectedTab == 'Links' && !label.contains('text') && !label.contains('exact')) return false;
                    if (_searchQuery.isNotEmpty && !s.request.displaySummary.toLowerCase().contains(_searchQuery)) return false;
                    return true;
                  }).toList();

                  if (filtered.isEmpty) {
                    return const Center(
                      child: Text(
                        'No search history yet.',
                        style: TextStyle(fontSize: 13.5, color: AppColors.lightTextSecondary),
                      ),
                    );
                  }

                  final now = DateTime.now();

                  return ListView.builder(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 110),
                    itemCount: filtered.length,
                    itemBuilder: (context, index) {
                      final s = filtered[index];
                      final isToday = s.createdAt.year == now.year &&
                          s.createdAt.month == now.month &&
                          s.createdAt.day == now.day;
                      final prevIsToday = index > 0 &&
                          filtered[index - 1].createdAt.year == now.year &&
                          filtered[index - 1].createdAt.month == now.month &&
                          filtered[index - 1].createdAt.day == now.day;
                      final showHeader = index == 0 || (isToday != prevIsToday);

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (showHeader)
                            Padding(
                              padding: EdgeInsets.only(top: index == 0 ? 0 : 8, bottom: 10),
                              child: Text(
                                isToday ? 'Today' : 'Earlier',
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.deepIndigo,
                                ),
                              ),
                            ),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: GestureDetector(
                              onTap: () {
                                searchCtrl.loadSession(s);
                                context.push('/results');
                              },
                              child: Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(color: AppColors.lavenderBorder),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: AppColors.lavenderCard,
                                            borderRadius: BorderRadius.circular(6),
                                          ),
                                          child: Text(
                                            s.request.modality.pillLabel.toUpperCase(),
                                            style: const TextStyle(
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.w800,
                                              color: AppColors.royalPurple,
                                            ),
                                          ),
                                        ),
                                        const Spacer(),
                                        Text(
                                          DateFormat(isToday ? 'HH:mm' : 'MMM d • HH:mm').format(s.createdAt),
                                          style: const TextStyle(fontSize: 10.5, color: AppColors.lightTextMuted),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      s.request.displaySummary,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.deepIndigo,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      s.results.isNotEmpty
                                          ? '${s.results.first.title} • ${s.results.length} matches'
                                          : '0 matches • ${s.totalLatencyMs}ms',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 12, color: AppColors.lightTextSecondary),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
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
}