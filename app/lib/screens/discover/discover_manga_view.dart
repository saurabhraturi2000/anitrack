import 'package:anitrack/models/media_model.dart';
import 'package:anitrack/screens/discover/providers/discover_state_provider.dart';
import 'package:anitrack/screens/discover/widgets/discover_poster_card.dart';
import 'package:anitrack/screens/discover/widgets/discover_release_section.dart';
import 'package:anitrack/screens/discover/widgets/discover_section_header.dart';
import 'package:anitrack/utils/app_colors.dart';
import 'package:anitrack/utils/routes.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class DiscoverMangaView extends ConsumerWidget {
  const DiscoverMangaView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final discoverManga = ref.watch(discoverMangaProvider);
    final colors = AppColors.of(context);

    return discoverManga.when(
      data: (data) {
        final trendingManga =
            data['trendingManga'] as MediaModel? ?? MediaModel(media: const []);
        final popularManga =
            data['popularManga'] as MediaModel? ?? MediaModel(media: const []);
        final releasesManga = data['releasesManga'] as MediaModel?;

        if (releasesManga == null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            ref.invalidate(discoverMangaProvider);
          });
          return Center(
            child: CircularProgressIndicator(color: colors.accent),
          );
        }

        return RefreshIndicator(
          color: colors.accent,
          onRefresh: () async {
            ref.invalidate(discoverMangaProvider);
            await ref.read(discoverMangaProvider.future);
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 28),
            children: [
              const DiscoverSectionHeader(title: 'Trending'),
              DiscoverPosterSection(
                data: trendingManga,
                detailRouteBasePath: Routes.mangaDetail,
              ),
              const DiscoverSectionHeader(title: 'Popular'),
              DiscoverPosterSection(
                data: popularManga,
                detailRouteBasePath: Routes.mangaDetail,
              ),
              const DiscoverSectionHeader(title: 'Releases'),
              DiscoverReleaseSection(
                data: releasesManga,
                detailRouteBasePath: Routes.mangaDetail,
                seriesLabel: 'Manga',
                movieLabel: 'One Shot',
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
                onPressed: () => ref.invalidate(discoverMangaProvider),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      ),
      loading: () => Center(
        child: CircularProgressIndicator(color: colors.accent),
      ),
    );
  }
}
