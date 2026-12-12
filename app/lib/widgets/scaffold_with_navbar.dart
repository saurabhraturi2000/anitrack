import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:anitrack/utils/app_colors.dart';
import 'package:anitrack/utils/auth_provider.dart';

class ScaffoldWithNavBar extends ConsumerStatefulWidget {
  final Widget child;
  const ScaffoldWithNavBar({
    required this.child,
    super.key,
  });
  @override
  ConsumerState<ScaffoldWithNavBar> createState() => _ScaffoldWithNavBarState();
}

class _ScaffoldWithNavBarState extends ConsumerState<ScaffoldWithNavBar> {
  int getCurrentIndex(String location, List<_NavItem> navItems) {
    for (var i = 0; i < navItems.length; i++) {
      final route = navItems[i].route;
      if (location == route || location.startsWith('$route/')) {
        return i;
      }
      if (route == '/settings' &&
          (location == '/settings' || location == '/appearance')) {
        return i;
      }
    }
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final String location = GoRouterState.of(context).uri.path;
    final colors = AppColors.of(context);
    final authState = ref.watch(authStateProvider);
    final isAuthenticated = authState.maybeWhen(
      data: (state) => state == AuthState.authenticated,
      orElse: () => false,
    );

    final navItems = <_NavItem>[
      if (isAuthenticated)
        const _NavItem(
          icon: Icons.home_rounded,
          label: 'HOME',
          route: '/home',
        ),
      const _NavItem(
        icon: Icons.local_fire_department_outlined,
        label: 'DISCOVER',
        route: '/discover',
      ),
      const _NavItem(
        icon: Icons.search_rounded,
        label: 'SEARCH',
        route: '/search',
      ),
      const _NavItem(
        icon: Icons.person_outline_rounded,
        label: 'PROFILE',
        route: '/profile',
      ),
      const _NavItem(
        icon: Icons.settings_outlined,
        label: 'SETTINGS',
        route: '/settings',
      ),
    ];

    final selectedIndex = getCurrentIndex(location, navItems);

    return Scaffold(
      body: widget.child,
      bottomNavigationBar: Container(
        color: colors.surface.withValues(alpha: 0.94),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: List.generate(navItems.length, (index) {
                final item = navItems[index];
                final selected = index == selectedIndex;
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () {
                        if (location != item.route) {
                          context.go(item.route);
                        }
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        curve: Curves.easeOut,
                        height: 54,
                        padding: EdgeInsets.symmetric(
                          horizontal: selected ? 4 : 0,
                        ),
                        decoration: BoxDecoration(
                          color:
                              selected ? colors.surfaceAlt : Colors.transparent,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: selected
                            ? Center(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        item.icon,
                                        color: colors.accent,
                                        size: 20,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        item.label,
                                        style: TextStyle(
                                          color: colors.accent,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: 0.2,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              )
                            : Center(
                                child: Icon(
                                  item.icon,
                                  color: colors.iconMuted,
                                  size: 26,
                                ),
                              ),
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.route,
  });

  final IconData icon;
  final String label;
  final String route;
}
