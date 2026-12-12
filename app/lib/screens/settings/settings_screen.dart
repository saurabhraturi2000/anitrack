import 'package:anitrack/utils/app_update_provider.dart';
import 'package:anitrack/utils/auth_provider.dart';
import 'package:anitrack/utils/app_colors.dart';
import 'package:anitrack/utils/routes.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = AppColors.of(context);
    final authState = ref.watch(authStateProvider);
    final updateState = ref.watch(appUpdateControllerProvider);
    final isAuthenticated = authState.maybeWhen(
      data: (state) => state == AuthState.authenticated,
      orElse: () => false,
    );
    final checking = updateState.phase == AppUpdatePhase.checking;
    final feedback = updateState.phase == AppUpdatePhase.available
        ? 'Version ${updateState.update!.version} is available.'
        : updateState.manual && updateState.update == null
        ? updateState.message
        : null;

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  IconButton(
                    onPressed: () => context.pop(),
                    icon: Icon(Icons.arrow_back, color: colors.iconMuted),
                  ),
                  const Spacer(),
                  Text(
                    'SETTINGS',
                    style: TextStyle(
                      color: colors.accent,
                      fontWeight: FontWeight.w700,
                      fontSize: 19,
                      letterSpacing: 1.0,
                    ),
                  ),
                  const Spacer(),
                  const SizedBox(width: 48),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                'App Settings',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              _SettingsGroup(
                items: [
                  _SettingsItemData(
                    Icons.palette_outlined,
                    'Appearance',
                    route: Routes.appearance,
                  ),
                  _SettingsItemData(
                    Icons.system_update_alt_rounded,
                    checking ? 'Checking for updates…' : 'Check for updates',
                    busy: checking,
                    onTap: checking
                        ? null
                        : () {
                            ref
                                .read(appUpdateControllerProvider.notifier)
                                .checkForUpdates(manual: true);
                          },
                  ),
                ],
              ),
              if (feedback != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      feedback,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: updateState.phase == AppUpdatePhase.error
                            ? Theme.of(context).colorScheme.error
                            : colors.textMuted,
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              FutureBuilder<PackageInfo>(
                future: PackageInfo.fromPlatform(),
                builder: (context, snapshot) {
                  final info = snapshot.data;
                  if (info == null) return const SizedBox.shrink();
                  return Text(
                    'Version ${info.version} (${info.buildNumber})',
                    style: TextStyle(
                      color: colors.iconMuted,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  );
                },
              ),
              const Spacer(),
              if (isAuthenticated)
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    onPressed: () async {
                      await ref.read(authStateProvider.notifier).logout();
                      if (context.mounted) {
                        context.go('/discover');
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: colors.accent,
                      foregroundColor: colors.actionText,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    child: const Text('Logout'),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup({required this.items});

  final List<_SettingsItemData> items;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        children: [
          for (int i = 0; i < items.length; i++)
            _SettingsRow(item: items[i], showDivider: i != items.length - 1),
        ],
      ),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({required this.item, required this.showDivider});

  final _SettingsItemData item;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final enabled = item.route != null || item.onTap != null;

    return Column(
      children: [
        InkWell(
          onTap: !enabled
              ? null
              : () {
                  if (item.onTap != null) {
                    item.onTap!();
                    return;
                  }
                  context.push(item.route!);
                },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: colors.surfaceAlt,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(item.icon, color: colors.accent, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    item.title,
                    style: TextStyle(
                      color: colors.textMuted,
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                if (item.busy)
                  const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else
                  Icon(Icons.chevron_right, color: colors.iconMuted, size: 24),
              ],
            ),
          ),
        ),
        if (showDivider)
          Divider(color: colors.divider, height: 1, thickness: 1),
      ],
    );
  }
}

class _SettingsItemData {
  const _SettingsItemData(
    this.icon,
    this.title, {
    this.route,
    this.onTap,
    this.busy = false,
  });

  final IconData icon;
  final String title;
  final String? route;
  final VoidCallback? onTap;
  final bool busy;
}
