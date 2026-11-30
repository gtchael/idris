import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../state/search_controller.dart';
import '../state/vault_controller.dart';

class AppShell extends ConsumerWidget {
  final StatefulNavigationShell navigationShell;

  const AppShell({super.key, required this.navigationShell});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vaultAsync = ref.watch(vaultControllerProvider);
    final activeEngines = vaultAsync.value?.activeEngineCount ?? 0;
    final ws = ref.watch(searchControllerProvider);
    final resultCount = ws.activeSession?.results.length ?? 0;

    return Scaffold(
      extendBody: true,
      drawer: Drawer(
        backgroundColor: AppColors.lightBackground,
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                child: Row(
                  children: [
                    Image.asset(
                      'assets.image/idris_logo.png',
                      width: 30,
                      height: 30,
                      errorBuilder: (_, __, ___) => const Icon(
                        Icons.travel_explore_rounded,
                        color: AppColors.royalPurple,
                        size: 30,
                      ),
                    ),
                    const SizedBox(width: 10),
                    const Text(
                      'IDRIS',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1,
                        color: AppColors.royalPurple,
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(color: AppColors.lavenderBorder),
              _drawerItem(
                icon: Icons.home_rounded,
                label: 'Home Search',
                onTap: () {
                  Navigator.pop(context);
                  navigationShell.goBranch(0);
                },
              ),
              _drawerItem(
                icon: Icons.troubleshoot_rounded,
                label: 'Live Results ($resultCount)',
                onTap: () {
                  Navigator.pop(context);
                  context.push('/results');
                },
              ),
              _drawerItem(
                icon: Icons.history_rounded,
                label: 'Search History',
                onTap: () {
                  Navigator.pop(context);
                  navigationShell.goBranch(1);
                },
              ),
              _drawerItem(
                icon: Icons.bookmark_rounded,
                label: 'Saved Collections',
                onTap: () {
                  Navigator.pop(context);
                  navigationShell.goBranch(2);
                },
              ),
              _drawerItem(
                icon: Icons.vpn_key_rounded,
                label: 'Provider Vault ($activeEngines active)',
                onTap: () {
                  Navigator.pop(context);
                  context.push('/providers');
                },
              ),
              _drawerItem(
                icon: Icons.settings_rounded,
                label: 'Settings',
                onTap: () {
                  Navigator.pop(context);
                  navigationShell.goBranch(3);
                },
              ),
            ],
          ),
        ),
      ),
      body: navigationShell,
      bottomNavigationBar: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
        child: Container(
          height: 64,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(32),
            boxShadow: [
              BoxShadow(
                color: AppColors.royalPurple.withValues(alpha: 0.14),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _NavItem(
                icon: Icons.home_rounded,
                active: navigationShell.currentIndex == 0,
                onTap: () => navigationShell.goBranch(0, initialLocation: true),
              ),
              _NavItem(
                icon: Icons.history_rounded,
                active: navigationShell.currentIndex == 1,
                onTap: () => navigationShell.goBranch(1, initialLocation: true),
              ),
              _NavItem(
                icon: Icons.bookmark_rounded,
                active: navigationShell.currentIndex == 2,
                onTap: () => navigationShell.goBranch(2, initialLocation: true),
              ),
              _NavItem(
                icon: Icons.settings_rounded,
                active: navigationShell.currentIndex == 3,
                onTap: () => navigationShell.goBranch(3, initialLocation: true),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _drawerItem({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        child: Row(
          children: [
            Icon(icon, color: AppColors.royalPurple, size: 22),
            const SizedBox(width: 16),
            Text(
              label,
              style: const TextStyle(
                color: AppColors.deepIndigo,
                fontWeight: FontWeight.w700,
                fontSize: 14.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final bool active;
  final VoidCallback onTap;

  const _NavItem({
    required this.icon,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        decoration: BoxDecoration(
          color: active ? AppColors.lavenderCard : Colors.transparent,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Icon(
          icon,
          size: 26,
          color: active ? AppColors.electricPurple : AppColors.lightTextMuted,
        ),
      ),
    );
  }
}