import 'package:anitrack/models/collection_model.dart';
import 'package:anitrack/screens/home/provider/home_state_provider.dart';
import 'package:anitrack/screens/home/widgets/home_anime_card.dart';
import 'package:anitrack/utils/api_service.dart';
import 'package:anitrack/utils/graphql.dart';
import 'package:anitrack/utils/routes.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class CurrentAnimeView extends ConsumerWidget {
  const CurrentAnimeView({
    super.key,
    this.showFinished = true,
    this.bottomPadding = 0,
  });

  final bool showFinished;
  final double bottomPadding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentAnimes = ref.watch(currentAnimesProvider);

    return currentAnimes.when(
      data: (data) {
        final releasingAnimes = data['releasing'] ?? const <Entry>[];
        final finishedAnimes = data['finished'] ?? const <Entry>[];

        return RefreshIndicator(
          onRefresh: () async {
            ApiService.instance.invalidateCacheContaining('MediaListCollection');
            ref.invalidate(currentAnimesProvider);
            await ref.read(currentAnimesProvider.future);
          },
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: _SectionHeader(
                  icon: Icons.live_tv_outlined,
                  title: 'RELEASING',
                ),
              ),
              SliverList.builder(
                itemCount: releasingAnimes.length,
                itemBuilder: (context, index) {
                  final entry = releasingAnimes[index];
                  return HomeAnimeCard(
                    key: ValueKey<int?>(entry.media?.id),
                    data: entry,
                    onMarkProgress: (nextProgress) => _saveProgress(
                      context,
                      ref,
                      entry,
                      nextProgress,
                    ),
                    onOpenDetails: entry.media?.id == null
                        ? null
                        : () => context.push(
                              '${Routes.animeDetail}/${entry.media!.id}',
                            ),
                  );
                },
              ),
              if (showFinished) ...[
                const SliverToBoxAdapter(
                  child: _SectionHeader(
                    icon: Icons.done_all,
                    title: 'FINISHED',
                  ),
                ),
                SliverList.builder(
                  itemCount: finishedAnimes.length,
                  itemBuilder: (context, index) {
                    final entry = finishedAnimes[index];
                    return HomeAnimeCard(
                      key: ValueKey<int?>(entry.media?.id),
                      data: entry,
                      onMarkProgress: (nextProgress) => _saveProgress(
                        context,
                        ref,
                        entry,
                        nextProgress,
                      ),
                      onOpenDetails: entry.media?.id == null
                          ? null
                          : () => context.push(
                                '${Routes.animeDetail}/${entry.media!.id}',
                              ),
                    );
                  },
                ),
              ],
              if (bottomPadding > 0)
                SliverToBoxAdapter(
                  child: SizedBox(height: bottomPadding),
                ),
            ],
          ),
        );
      },
      error: (error, _) => Center(
        child: Text(error.toString()),
      ),
      loading: () => const Center(
        child: CircularProgressIndicator(),
      ),
    );
  }

  Future<void> _saveProgress(
    BuildContext context,
    WidgetRef ref,
    Entry data,
    int nextProgress,
  ) async {
    final mediaId = data.media?.id;
    if (mediaId == null) return;

    final totalEpisodes = data.media?.episodes;
    final status = (totalEpisodes != null &&
            totalEpisodes > 0 &&
            nextProgress >= totalEpisodes)
        ? 'COMPLETED'
        : 'CURRENT';

    try {
      await ApiService.instance.request(
        GqlQuery.saveMediaListEntry,
        {
          'mediaId': mediaId,
          'progress': nextProgress,
          'status': status,
        },
      );
      ApiService.instance.invalidateCacheContaining('MediaListCollection');
      ref.invalidate(currentAnimesProvider);
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    }
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.icon, required this.title});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            icon,
            color: Theme.of(context).colorScheme.primary,
            size: 20,
          ),
          const SizedBox(width: 8),
          Text(
            title,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.6,
                ),
          ),
        ],
      ),
    );
  }
}
