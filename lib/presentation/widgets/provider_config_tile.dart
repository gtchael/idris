import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants/provider_catalog.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../domain/models/provider_status.dart';

class ProviderConfigTile extends StatefulWidget {
  final ProviderCatalogEntry entry;
  final String? currentKey;
  final bool isEnabled;
  final bool isPinging;
  final ProviderPingResult? lastPing;
  final ValueChanged<bool> onToggleEnabled;
  final ValueChanged<String> onSaveKey;
  final VoidCallback onTestConnection;

  const ProviderConfigTile({
    super.key,
    required this.entry,
    required this.currentKey,
    required this.isEnabled,
    required this.isPinging,
    required this.lastPing,
    required this.onToggleEnabled,
    required this.onSaveKey,
    required this.onTestConnection,
  });

  @override
  State<ProviderConfigTile> createState() => _ProviderConfigTileState();
}

class _ProviderConfigTileState extends State<ProviderConfigTile> {
  late final TextEditingController _keyController;
  bool _obscure = true;

  @override
  void initState() {
    super.initState();
    _keyController = TextEditingController(text: widget.currentKey ?? '');
  }

  @override
  void didUpdateWidget(covariant ProviderConfigTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((widget.currentKey ?? '') != _keyController.text &&
        oldWidget.currentKey != widget.currentKey) {
      _keyController.text = widget.currentKey ?? '';
    }
  }

  @override
  void dispose() {
    _keyController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.entry;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final hasKey = widget.currentKey != null && widget.currentKey!.isNotEmpty;
    final showKeyField = e.requiresKey || e.envVarName.isNotEmpty;

    final (String statusLabel, Color statusColor) = !widget.isEnabled
        ? ('Disabled', AppColors.darkTextMuted)
        : (!e.requiresKey
            ? ('Active · Keyless', AppColors.signalEmerald)
            : (hasKey
                ? ('Active · Key Configured', AppColors.signalEmerald)
                : ('Inactive · Add Free Key', AppColors.warmAmber)));

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            e.name,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: statusColor.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              statusLabel,
                              style: AppTypography.mono(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: statusColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(e.subtitle, style: theme.textTheme.bodySmall),
                      const SizedBox(height: 6),
                      Text(
                        'Free Quota: ${e.freeTierQuota}',
                        style: AppTypography.mono(
                          fontSize: 11,
                          color: AppColors.cyanInfo,
                        ),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: widget.isEnabled,
                  onChanged: widget.onToggleEnabled,
                ),
              ],
            ),

            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final m in e.modalities)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppColors.darkSurfaceElevated
                          : AppColors.lightSurfaceElevated,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      m.pillLabel,
                      style: theme.textTheme.labelSmall,
                    ),
                  ),
              ],
            ),

            if (showKeyField) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _keyController,
                      obscureText: _obscure && e.id != 'openalex',
                      style: AppTypography.mono(fontSize: 12),
                      decoration: InputDecoration(
                        hintText: e.keyHint,
                        isDense: true,
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscure
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                            size: 17,
                          ),
                          onPressed: () =>
                              setState(() => _obscure = !_obscure),
                        ),
                      ),
                      onSubmitted: widget.onSaveKey,
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.tonal(
                    onPressed: () {
                      widget.onSaveKey(_keyController.text);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Saved ${e.name} credential')),
                      );
                    },
                    child: const Text('Save'),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                e.setupInstructions,
                style: theme.textTheme.bodySmall,
              ),
            ],

            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    side: BorderSide.none,
                    backgroundColor: isDark
                        ? AppColors.darkSurfaceElevated
                        : AppColors.lightSurfaceElevated,
                  ),
                  onPressed: widget.isPinging ? null : widget.onTestConnection,
                  icon: widget.isPinging
                      ? const SizedBox(
                          width: 13,
                          height: 13,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.network_check, size: 15),
                  label: const Text('Test Connection'),
                ),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: () async {
                    final uri = Uri.tryParse(e.signupUrl);
                    if (uri != null) {
                      await launchUrl(
                        uri,
                        mode: LaunchMode.externalApplication,
                      );
                    }
                  },
                  icon: const Icon(Icons.open_in_new, size: 14),
                  label: Text(
                    e.requiresKey ? 'Get Free Key' : 'API Docs',
                  ),
                ),
                if (widget.lastPing != null)
                  Text(
                    widget.lastPing!.message,
                    style: AppTypography.mono(
                      fontSize: 11,
                      color: widget.lastPing!.success
                          ? AppColors.signalEmerald
                          : AppColors.crimson,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
