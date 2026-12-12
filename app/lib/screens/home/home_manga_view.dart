import 'package:anitrack/models/collection_model.dart';
import 'package:anitrack/screens/home/provider/home_state_provider.dart';
import 'package:anitrack/screens/home/widgets/home_anime_card.dart';
import 'package:anitrack/utils/api_service.dart';
import 'package:anitrack/utils/graphql.dart';
import 'package:anitrack/utils/routes.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class CurrentMangaView extends ConsumerStatefulWidget {
  const CurrentMangaView({
    super.key,
    this.showFinished = true,
    this.bottomPadding = 0,
  });

  final bool showFinished;
  final double bottomPadding;

  @override
  ConsumerState<CurrentMangaView> createState() => _CurrentMangaViewState();
}

class _CurrentMangaViewState extends ConsumerState<CurrentMangaView> {
  late final ScrollController _scrollController;

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController()..addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 280) {
      ref.read(currentMangaFeedProvider.notifier).loadMore();
    }
  }

  @override
  Widget build(BuildContext context) {
    final feed = ref.watch(currentMangaFeedProvider);
    final releasingMangas = feed.releasingEntries;
    final finishedMangas = feed.finishedEntries;

    if (feed.isInitialLoading && !feed.hasLoadedAnything) {
      return const Center(child: CircularProgressIndicator());
    }

    if (feed.errorMessage != null && !feed.hasLoadedAnything) {
      return Center(child: Text(feed.errorMessage!));
    }

    return RefreshIndicator(
      onRefresh: ref.read(currentMangaFeedProvider.notifier).refresh,
      child: CustomScrollView(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          const SliverToBoxAdapter(
            child: _MangaSectionHeader(
              icon: Icons.menu_book_rounded,
              title: 'RELEASING',
            ),
          ),
          SliverList.builder(
            itemCount: releasingMangas.length,
            itemBuilder: (context, index) {
              final entry = releasingMangas[index];
              return HomeAnimeCard(
                key: ValueKey<int?>(entry.media?.id),
                data: entry,
                onMarkProgress: (nextProgress) =>
                    _saveProgress(context, entry, nextProgress),
                onOpenDetails: entry.media?.id == null
                    ? null
                    : () => context.push(
                          '${Routes.mangaDetail}/${entry.media!.id}',
                        ),
              );
            },
          ),
          if (widget.showFinished && feed.showFinishedSection) ...[
            const SliverToBoxAdapter(
              child: _MangaSectionHeader(
                icon: Icons.done_all,
                title: 'FINISHED',
              ),
            ),
            SliverList.builder(
              itemCount: finishedMangas.length,
              itemBuilder: (context, index) {
                final entry = finishedMangas[index];
                return HomeAnimeCard(
                  key: ValueKey<int?>(entry.media?.id),
                  data: entry,
                  onMarkProgress: (nextProgress) =>
                      _saveProgress(context, entry, nextProgress),
                  onOpenDetails: entry.media?.id == null
                      ? null
                      : () => context.push(
                            '${Routes.mangaDetail}/${entry.media!.id}',
                          ),
                );
              },
            ),
          ],
          if (feed.isLoadingMore)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Center(child: CircularProgressIndicator()),
              ),
            ),
          if (feed.errorMessage != null && feed.hasLoadedAnything)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: Text(
                  feed.errorMessage!,
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          if (widget.bottomPadding > 0)
            SliverToBoxAdapter(
              child: SizedBox(height: widget.bottomPadding),
            ),
        ],
      ),
    );
  }

  Future<void> _saveProgress(
    BuildContext context,
    Entry entry,
    int nextProgress,
  ) async {
    final mediaId = entry.media?.id;
    if (mediaId == null) return;

    final totalChapters = entry.media?.episodes;
    final status = (totalChapters != null &&
            totalChapters > 0 &&
            nextProgress >= totalChapters)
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
      await ref.read(currentMangaFeedProvider.notifier).refresh();
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    }
  }
}

class _MangaSectionHeader extends StatelessWidget {
  const _MangaSectionHeader({required this.icon, required this.title});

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
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.6,
                ),
          ),
        ],
      ),
    );
  }
}
