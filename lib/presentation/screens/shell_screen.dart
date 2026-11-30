import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../state/search_controller.dart';
import '../state/vault_controller.dart';

class ShellScreen extends ConsumerStatefulWidget {
  final StatefulNavigationShell navigationShell;

  const ShellScreen({
    super.key,
    required this.navigationShell,
  });

  @override
  ConsumerState<ShellScreen> createState() => _ShellScreenState();
}

class _ShellScreenState extends ConsumerState<ShellScreen> {
  bool _railExtended = true;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final isWide = width >= 760;
    final themeMode = ref.watch(themeModeProvider);
    final searchState = ref.watch(searchControllerProvider);
    final vaultAsync = ref.watch(vaultControllerProvider);

    final hitCount = searchState.activeSession?.results.length ?? 0;
    final activeEngines = vaultAsync.value?.activeEngineCount ?? 14;

    if (!isWide) {
      return Scaffold(
        appBar: AppBar(
          title: Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: AppColors.electricCobalt,
                  borderRadius: BorderRadius.circular(7),
                ),
                child: const Icon(
                  Icons.travel_explore,
                  size: 17,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 10),
              const Text('IDRIS'),
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.signalEmerald.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Text(
                  '$activeEngines engines',
                  style: AppTypography.mono(
                    fontSize: 10.5,
                    color: AppColors.signalEmerald,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          actions: [
            IconButton(
              tooltip: 'Toggle Light / Dark Theme',
              onPressed: () =>
                  ref.read(themeModeProvider.notifier).toggleTheme(),
              icon: Icon(
                themeMode == ThemeMode.dark
                    ? Icons.light_mode_outlined
                    : Icons.dark_mode_outlined,
              ),
            ),
          ],
        ),
        body: widget.navigationShell,
        bottomNavigationBar: NavigationBar(
          selectedIndex: widget.navigationShell.currentIndex,
          onDestinationSelected: (index) {
            widget.navigationShell.goBranch(
              index,
              initialLocation: index == widget.navigationShell.currentIndex,
            );
          },
          destinations: [
            const NavigationDestination(
              icon: Icon(Icons.manage_search_outlined),
              selectedIcon: Icon(Icons.manage_search),
              label: 'OmniSearch',
            ),
            NavigationDestination(
              icon: Badge(
                isLabelVisible: hitCount > 0,
                label: Text('$hitCount'),
                child: const Icon(Icons.troubleshoot_outlined),
              ),
              selectedIcon: Badge(
                isLabelVisible: hitCount > 0,
                label: Text('$hitCount'),
                child: const Icon(Icons.troubleshoot),
              ),
              label: 'Results',
            ),
            const NavigationDestination(
              icon: Icon(Icons.bookmarks_outlined),
              selectedIcon: Icon(Icons.bookmarks),
              label: 'Local Vault',
            ),
            NavigationDestination(
              icon: Badge(
                backgroundColor: AppColors.signalEmerald,
                label: Text('$activeEngines'),
                child: const Icon(Icons.vpn_key_outlined),
              ),
              selectedIcon: Badge(
                backgroundColor: AppColors.signalEmerald,
                label: Text('$activeEngines'),
                child: const Icon(Icons.vpn_key),
              ),
              label: 'Providers',
            ),
          ],
        ),
      );
    }

    return Scaffold(
      body: Row(
        children: [
          NavigationRail(
            extended: _railExtended && width >= 1040,
            selectedIndex: widget.navigationShell.currentIndex,
            onDestinationSelected: (index) {
              widget.navigationShell.goBranch(
                index,
                initialLocation: index == widget.navigationShell.currentIndex,
              );
            },
            leading: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Column(
                children: [
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () =>
                        setState(() => _railExtended = !_railExtended),
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(
                              color: AppColors.electricCobalt,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Icon(
                              Icons.travel_explore,
                              size: 18,
                              color: Colors.white,
                            ),
                          ),
                          if (_railExtended && width >= 1040) ...[
                            const SizedBox(width: 10),
                            Text(
                              'IDRIS',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            trailing: Expanded(
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: IconButton(
                    tooltip: 'Toggle Light / Dark Theme',
                    onPressed: () =>
                        ref.read(themeModeProvider.notifier).toggleTheme(),
                    icon: Icon(
                      themeMode == ThemeMode.dark
                          ? Icons.light_mode_outlined
                          : Icons.dark_mode_outlined,
                    ),
                  ),
                ),
              ),
            ),
            destinations: [
              const NavigationRailDestination(
                icon: Icon(Icons.manage_search_outlined),
                selectedIcon: Icon(Icons.manage_search),
                label: Text('OmniSearch'),
              ),
              NavigationRailDestination(
                icon: Badge(
                  isLabelVisible: hitCount > 0,
                  label: Text('$hitCount'),
                  child: const Icon(Icons.troubleshoot_outlined),
                ),
                selectedIcon: Badge(
                  isLabelVisible: hitCount > 0,
                  label: Text('$hitCount'),
                  child: const Icon(Icons.troubleshoot),
                ),
                label: const Text('Results & Forensics'),
              ),
              const NavigationRailDestination(
                icon: Icon(Icons.bookmarks_outlined),
                selectedIcon: Icon(Icons.bookmarks),
                label: Text('Local Vault'),
              ),
              NavigationRailDestination(
                icon: Badge(
                  backgroundColor: AppColors.signalEmerald,
                  label: Text('$activeEngines'),
                  child: const Icon(Icons.vpn_key_outlined),
                ),
                selectedIcon: Badge(
                  backgroundColor: AppColors.signalEmerald,
                  label: Text('$activeEngines'),
                  child: const Icon(Icons.vpn_key),
                ),
                label: const Text('Provider Vault'),
              ),
            ],
          ),
          const VerticalDivider(width: 1),
          Expanded(child: widget.navigationShell),
        ],
      ),
    );
  }
}
