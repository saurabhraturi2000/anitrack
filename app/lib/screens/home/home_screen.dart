import 'package:anitrack/screens/auth/login_screen.dart';
import 'package:anitrack/screens/home/home_anime_view.dart';
import 'package:anitrack/screens/home/home_manga_view.dart';
import 'package:anitrack/utils/app_colors.dart';
import 'package:anitrack/utils/auth_provider.dart';
import 'package:anitrack/utils/routes.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

enum _WatchType { anime, manga }

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref
        .watch(authStateProvider)
        .when(
          loading: () =>
              const Scaffold(body: Center(child: CircularProgressIndicator())),
          error: (_, _) => Scaffold(
            body: Center(
              child: TextButton.icon(
                onPressed: () => ref.invalidate(authStateProvider),
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Retry sign-in'),
              ),
            ),
          ),
          data: (auth) => auth == AuthState.authenticated
              ? const _Watchlist()
              : const LoginScreen(),
        );
  }
}

class _Watchlist extends StatefulWidget {
  const _Watchlist();

  @override
  State<_Watchlist> createState() => _WatchlistState();
}

class _WatchlistState extends State<_Watchlist> {
  _WatchType _type = _WatchType.anime;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        centerTitle: false,
        scrolledUnderElevation: 0,
        toolbarHeight: 60,
        titleSpacing: 0,
        title: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.only(left: 16),
          child: Row(
            children: [
              _pill(
                _WatchType.anime,
                Icons.play_circle_outline_rounded,
                'Anime',
              ),
              const SizedBox(width: 8),
              _pill(_WatchType.manga, Icons.menu_book_rounded, 'Manga'),
            ],
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Activities',
            onPressed: () => context.push(Routes.activities),
            color: colors.iconMuted,
            icon: const Icon(Icons.history_rounded),
          ),
          IconButton(
            tooltip: 'Notifications',
            onPressed: () => context.push(Routes.notifications),
            color: colors.iconMuted,
            icon: const Icon(Icons.notifications_none_rounded),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        top: false,
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: _type == _WatchType.anime
                ? const CurrentAnimeView()
                : const CurrentMangaView(),
          ),
        ),
      ),
    );
  }

  Widget _pill(_WatchType type, IconData icon, String label) {
    final colors = AppColors.of(context);
    final selected = _type == type;
    final foreground = selected ? colors.accent : colors.textMuted;
    return ChoiceChip(
      selected: selected,
      onSelected: (_) => setState(() => _type = type),
      showCheckmark: false,
      avatar: Icon(icon, size: 17, color: foreground),
      labelPadding: const EdgeInsets.symmetric(horizontal: 5),
      label: Text(label),
      labelStyle: TextStyle(
        color: foreground,
        fontSize: 13,
        fontWeight: FontWeight.w600,
      ),
      selectedColor: colors.accent.withValues(alpha: 0.15),
      backgroundColor: colors.surface,
      shape: const StadiumBorder(),
      side: BorderSide.none,
    );
  }
}
