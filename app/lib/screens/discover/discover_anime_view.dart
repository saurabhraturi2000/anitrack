import 'package:anitrack/models/media_model.dart';
import 'package:anitrack/screens/discover/providers/discover_state_provider.dart';
import 'package:anitrack/screens/discover/widgets/discover_poster_card.dart';
import 'package:anitrack/screens/discover/widgets/discover_release_section.dart';
import 'package:anitrack/screens/discover/widgets/discover_section_header.dart';
import 'package:anitrack/utils/app_colors.dart';
import 'package:anitrack/utils/routes.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class DiscoverAnimeView extends ConsumerWidget {
  const DiscoverAnimeView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final discoverAnime = ref.watch(discoverAnimeProvider);
    final colors = AppColors.of(context);

    return discoverAnime.when(
      data: (data) {
        final trendingAnime =
            data['trendingAnime'] ?? MediaModel(media: const []);
        final popularAnime =
            data['popularAnime'] ?? MediaModel(media: const []);
        final releasesAnime = data['releasesAnime'];
        final upcomingAnime =
            data['upcomingAnime'] ?? MediaModel(media: const []);

        // Hot reload can keep pre-releases provider state; refresh once.
        if (releasesAnime == null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            ref.invalidate(discoverAnimeProvider);
          });
          return Center(child: CircularProgressIndicator(color: colors.accent));
        }

        return RefreshIndicator(
          color: colors.accent,
          onRefresh: () async {
            ref.invalidate(discoverAnimeProvider);
            await ref.read(discoverAnimeProvider.future);
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 28),
            children: [
              const DiscoverSectionHeader(title: 'Trending'),
              DiscoverPosterSection(
                data: trendingAnime,
                detailRouteBasePath: Routes.animeDetail,
              ),
              const DiscoverSectionHeader(title: 'Popular'),
              DiscoverPosterSection(
                data: popularAnime,
                detailRouteBasePath: Routes.animeDetail,
              ),
              DiscoverSectionHeader(
                title: 'Releases',
                onTap: () => context.push('${Routes.schedule}?scope=all'),
              ),
              DiscoverReleaseSection(
                data: releasesAnime,
                detailRouteBasePath: Routes.animeDetail,
              ),
              const DiscoverSectionHeader(title: 'Anticipated'),
              DiscoverPosterSection(
                data: upcomingAnime,
                detailRouteBasePath: Routes.animeDetail,
              ),
            ],
          ),
        );
      },
      error: (error, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                error.toString(),
                textAlign: TextAlign.center,
                style: TextStyle(color: colors.textMuted),
              ),
              const SizedBox(height: 12),
              TextButton(
                onPressed: () => ref.invalidate(discoverAnimeProvider),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      ),
      loading: () =>
          Center(child: CircularProgressIndicator(color: colors.accent)),
    );
  }
}
