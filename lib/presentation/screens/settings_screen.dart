import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/auth/auth_service.dart';
import '../../core/constants/provider_catalog.dart';
import '../../core/theme/app_colors.dart';
import '../state/vault_controller.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    final isDark = themeMode == ThemeMode.dark;
    final vaultAsync = ref.watch(vaultControllerProvider);
    final activeEngines =
        vaultAsync.value?.activeEngineCount ?? ProviderCatalog.entries.length;
    final user = ref.watch(authStateProvider).value ??
        ref.read(authServiceProvider).currentUser;
    final displayName = (user?.displayName != null &&
            user!.displayName!.trim().isNotEmpty)
        ? user.displayName!.trim()
        : 'IDRIS Detective';
    final displayEmail = (user?.email != null && user!.email!.trim().isNotEmpty)
        ? user.email!.trim()
        : 'Signed in via Firebase Auth';

    final textPrimary = isDark ? Colors.white : AppColors.deepIndigo;
    final textSecondary =
        isDark ? const Color(0xFFB8AEE0) : AppColors.lightTextSecondary;
    final cardColor = isDark ? const Color(0xFF1A1430) : Colors.white;
    final borderColor =
        isDark ? const Color(0xFF332859) : AppColors.lavenderBorder;
    final accentPurple =
        isDark ? const Color(0xFFA78BFA) : AppColors.royalPurple;

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: isDark
              ? const [
                  Color(0xFF0E0B1A),
                  Color(0xFF16102B),
                  Color(0xFF1F163D),
                ]
              : const [
                  AppColors.lightBackground,
                  Color(0xFFEDE7FF),
                  Color(0xFFD5C5FF),
                ],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 110),
          children: [
            Row(
              children: [
                IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  icon: Icon(Icons.notes_rounded, color: textPrimary, size: 26),
                  onPressed: () => Scaffold.of(context).openDrawer(),
                ),
                const SizedBox(width: 12),
                Text(
                  'Settings',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: textPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: cardColor,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: const BoxDecoration(
                      color: AppColors.royalPurple,
                      shape: BoxShape.circle,
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: (user?.photoURL != null && user!.photoURL!.isNotEmpty)
                        ? Image.network(
                            user.photoURL!,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => const Icon(
                              Icons.person_rounded,
                              color: Colors.white,
                              size: 24,
                            ),
                          )
                        : const Icon(
                            Icons.person_rounded,
                            color: Colors.white,
                            size: 24,
                          ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          displayName,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          displayEmail,
                          style: TextStyle(fontSize: 12, color: textSecondary),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Container(
              decoration: BoxDecoration(
                color: cardColor,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                children: [
                  SwitchListTile(
                    secondary:
                        Icon(Icons.dark_mode_rounded, color: accentPurple),
                    title: Text(
                      'Dark Mode',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                        color: textPrimary,
                      ),
                    ),
                    subtitle: Text(
                      'Switch between Lavender Light & Midnight Indigo',
                      style: TextStyle(fontSize: 11.5, color: textSecondary),
                    ),
                    value: isDark,
                    activeColor: AppColors.royalPurple,
                    onChanged: (val) {
                      ref.read(themeModeProvider.notifier).state =
                          val ? ThemeMode.dark : ThemeMode.light;
                    },
                  ),
                  Divider(height: 1, color: borderColor),
                  ListTile(
                    leading: Icon(Icons.vpn_key_rounded, color: accentPurple),
                    title: Text(
                      'Provider Vault ($activeEngines Active)',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                        color: textPrimary,
                      ),
                    ),
                    subtitle: Text(
                      'Configure free API keys & ephemeral image relay',
                      style: TextStyle(fontSize: 11.5, color: textSecondary),
                    ),
                    trailing:
                        Icon(Icons.chevron_right_rounded, color: accentPurple),
                    onTap: () => context.push('/providers'),
                  ),
                  Divider(height: 1, color: borderColor),
                  ListTile(
                    leading:
                        Icon(Icons.auto_awesome_rounded, color: accentPurple),
                    title: Text(
                      'Replay Onboarding Tour',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                        color: textPrimary,
                      ),
                    ),
                    trailing:
                        Icon(Icons.chevron_right_rounded, color: accentPurple),
                    onTap: () => context.go('/onboarding'),
                  ),
                  Divider(height: 1, color: borderColor),
                  ListTile(
                    leading: Icon(
                      Icons.history_rounded,
                      color: accentPurple,
                    ),
                    title: Text(
                      'Manage Search History',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                        color: textPrimary,
                      ),
                    ),
                    trailing: Icon(
                      Icons.chevron_right_rounded,
                      color: accentPurple,
                    ),
                    onTap: () => context.go('/vault'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Container(
              decoration: BoxDecoration(
                color: cardColor,
                borderRadius: BorderRadius.circular(20),
              ),
              child: ListTile(
                leading: const Icon(
                  Icons.logout_rounded,
                  color: AppColors.crimson,
                ),
                title: const Text(
                  'Sign Out',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: AppColors.crimson,
                  ),
                ),
                onTap: () {
                  showDialog<void>(
                    context: context,
                    builder: (dialogContext) => AlertDialog(
                      backgroundColor: cardColor,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                      title: Text(
                        'Sign Out',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: textPrimary,
                        ),
                      ),
                      content: Text(
                        'Are you sure you want to sign out of your local session?',
                        style: TextStyle(color: textSecondary),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(dialogContext),
                          child: Text(
                            'Cancel',
                            style: TextStyle(color: textSecondary),
                          ),
                        ),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.crimson,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: () async {
                            Navigator.pop(dialogContext);
                            await ref.read(authServiceProvider).signOut();
                            if (context.mounted) {
                              context.go('/auth');
                            }
                          },
                          child: const Text('Sign Out'),
                        ),
                      ],
                    ),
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