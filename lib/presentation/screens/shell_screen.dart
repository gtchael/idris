import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../state/search_controller.dart';
import '../state/vault_controller.dart';

class ShellScreen extends ConsumerWidget {
  final StatefulNavigationShell navigationShell;

  const ShellScreen({super.key, required this.navigationShell});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final vaultAsync = ref.watch(vaultControllerProvider);
    final activeEngines = vaultAsync.value?.activeEngineCount ?? 0;
    final ws = ref.watch(searchControllerProvider);
    final resultCount = ws.activeSession?.results.length ?? 0;

    final surfaceColor = isDark ? const Color(0xFF1A1430) : Colors.white;
    final drawerBg =
        isDark ? const Color(0xFF120E24) : AppColors.lightBackground;
    final textPrimary = isDark ? Colors.white : AppColors.deepIndigo;
    final accentPurple =
        isDark ? const Color(0xFFA78BFA) : AppColors.royalPurple;
    final borderColor =
        isDark ? const Color(0xFF332859) : AppColors.lavenderBorder;
    final activePill =
        isDark ? const Color(0xFF2B214D) : AppColors.lavenderCard;

    return Scaffold(
      extendBody: true,
      drawer: Drawer(
        backgroundColor: drawerBg,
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
                      errorBuilder: (_, __, ___) => Icon(
                        Icons.travel_explore_rounded,
                        color: accentPurple,
                        size: 30,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'IDRIS',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1,
                        color: accentPurple,
                      ),
                    ),
                  ],
                ),
              ),
              Divider(color: borderColor),
              _drawerItem(
                icon: Icons.home_rounded,
                label: 'Home Search',
                textPrimary: textPrimary,
                accentPurple: accentPurple,
                onTap: () {
                  Navigator.pop(context);
                  navigationShell.goBranch(0);
                },
              ),
              _drawerItem(
                icon: Icons.troubleshoot_rounded,
                label: 'Live Results ($resultCount)',
                textPrimary: textPrimary,
                accentPurple: accentPurple,
                onTap: () {
                  Navigator.pop(context);
                  context.push('/results');
                },
              ),
              _drawerItem(
                icon: Icons.history_rounded,
                label: 'Search History',
                textPrimary: textPrimary,
                accentPurple: accentPurple,
                onTap: () {
                  Navigator.pop(context);
                  navigationShell.goBranch(1);
                },
              ),
              _drawerItem(
                icon: Icons.bookmark_rounded,
                label: 'Saved Collections',
                textPrimary: textPrimary,
                accentPurple: accentPurple,
                onTap: () {
                  Navigator.pop(context);
                  navigationShell.goBranch(2);
                },
              ),
              _drawerItem(
                icon: Icons.vpn_key_rounded,
                label: 'Provider Vault ($activeEngines active)',
                textPrimary: textPrimary,
                accentPurple: accentPurple,
                onTap: () {
                  Navigator.pop(context);
                  context.push('/providers');
                },
              ),
              _drawerItem(
                icon: Icons.settings_rounded,
                label: 'Settings',
                textPrimary: textPrimary,
                accentPurple: accentPurple,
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
            color: surfaceColor,
            borderRadius: BorderRadius.circular(32),
            border: isDark ? Border.all(color: borderColor) : null,
            boxShadow: [
              BoxShadow(
                color: AppColors.royalPurple
                    .withValues(alpha: isDark ? 0.3 : 0.14),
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
                activePill: activePill,
                accentPurple: accentPurple,
                onTap: () => navigationShell.goBranch(0, initialLocation: true),
              ),
              _NavItem(
                icon: Icons.history_rounded,
                active: navigationShell.currentIndex == 1,
                activePill: activePill,
                accentPurple: accentPurple,
                onTap: () => navigationShell.goBranch(1, initialLocation: true),
              ),
              _NavItem(
                icon: Icons.bookmark_rounded,
                active: navigationShell.currentIndex == 2,
                activePill: activePill,
                accentPurple: accentPurple,
                onTap: () => navigationShell.goBranch(2, initialLocation: true),
              ),
              _NavItem(
                icon: Icons.settings_rounded,
                active: navigationShell.currentIndex == 3,
                activePill: activePill,
                accentPurple: accentPurple,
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
    required Color textPrimary,
    required Color accentPurple,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        child: Row(
          children: [
            Icon(icon, color: accentPurple, size: 22),
            const SizedBox(width: 16),
            Text(
              label,
              style: TextStyle(
                color: textPrimary,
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
  final Color activePill;
  final Color accentPurple;
  final VoidCallback onTap;

  const _NavItem({
    required this.icon,
    required this.active,
    required this.activePill,
    required this.accentPurple,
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
          color: active ? activePill : Colors.transparent,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Icon(
          icon,
          size: 26,
          color: active ? accentPurple : AppColors.lightTextMuted,
        ),
      ),
    );
  }
}