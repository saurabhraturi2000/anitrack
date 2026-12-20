import 'package:anitrack/screens/auth/login_screen.dart';
import 'package:anitrack/screens/home/home_anime_view.dart';
import 'package:anitrack/screens/home/home_manga_view.dart';
import 'package:anitrack/utils/app_colors.dart';
import 'package:anitrack/utils/auth_provider.dart';
import 'package:anitrack/utils/routes.dart';
import 'package:anitrack/widgets/media_type_app_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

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
  MediaTab _type = MediaTab.anime;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Scaffold(
      appBar: MediaTypeAppBar(
        selected: _type,
        onChanged: (type) => setState(() => _type = type),
        actions: [
          IconButton(
            tooltip: 'Schedule',
            visualDensity: VisualDensity.compact,
            onPressed: () => context.push(Routes.schedule),
            color: colors.iconMuted,
            icon: const Icon(Icons.calendar_month_rounded),
          ),
          IconButton(
            tooltip: 'Activities',
            visualDensity: VisualDensity.compact,
            onPressed: () => context.push(Routes.activities),
            color: colors.iconMuted,
            icon: const Icon(Icons.history_rounded),
          ),
          IconButton(
            tooltip: 'Notifications',
            visualDensity: VisualDensity.compact,
            onPressed: () => context.push(Routes.notifications),
            color: colors.iconMuted,
            icon: const Icon(Icons.notifications_none_rounded),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: SafeArea(
        top: false,
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: _type == MediaTab.anime
                ? const CurrentAnimeView()
                : const CurrentMangaView(),
          ),
        ),
      ),
    );
  }
}
