import 'package:anitrack/models/collection_model.dart';
import 'package:anitrack/screens/home/widgets/home_anime_card.dart';
import 'package:anitrack/utils/app_colors.dart';
import 'package:anitrack/utils/routes.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class Watchlist extends StatefulWidget {
  const Watchlist({
    super.key,
    required this.isManga,
    required this.releasing,
    required this.finished,
    required this.onRefresh,
    required this.onMarkProgress,
    this.onLoadMore,
    this.isLoadingMore = false,
    this.hasError = false,
  });

  final bool isManga;
  final List<Entry> releasing;
  final List<Entry> finished;
  final Future<void> Function() onRefresh;
  final Future<void> Function(Entry, int) onMarkProgress;
  final VoidCallback? onLoadMore;
  final bool isLoadingMore;
  final bool hasError;

  @override
  State<Watchlist> createState() => _WatchlistState();
}

class _WatchlistState extends State<Watchlist> {
  bool _expanded = true;

  @override
  Widget build(BuildContext context) {
    final isManga = widget.isManga;
    final releasing = widget.releasing;
    final finished = widget.finished;
    final scope = isManga ? 'manga' : 'anime';
    final empty = releasing.isEmpty && finished.isEmpty;
    final showFooter = finished.isEmpty || _expanded;
    return RefreshIndicator(
      onRefresh: widget.onRefresh,
      child: NotificationListener<ScrollUpdateNotification>(
        onNotification: (event) {
          if (event.depth == 0 &&
              event.metrics.axis == Axis.vertical &&
              event.metrics.extentAfter < 280 &&
              (event.scrollDelta ?? 0) > 0 &&
              showFooter &&
              !widget.hasError &&
              !widget.isLoadingMore) {
            widget.onLoadMore?.call();
          }
          return false;
        },
        child: CustomScrollView(
          key: PageStorageKey('watchlist-$scope'),
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            if (releasing.isNotEmpty)
              _section(
                context,
                title: isManga ? 'Releasing' : 'Airing Now',
                entries: releasing,
              ),
            if (finished.isNotEmpty)
              _section(
                context,
                title: isManga ? 'Completed' : 'Finished Airing',
                entries: finished,
                finished: true,
              ),
            if (empty && widget.hasError)
              HomeMessage(
                icon: Icons.cloud_off_rounded,
                title: 'Couldn’t load your watchlist',
                action: 'Try again',
                onPressed: widget.onRefresh,
              )
            else if (empty &&
                widget.onLoadMore == null &&
                !widget.isLoadingMore)
              HomeMessage(
                icon: isManga ? Icons.menu_book_rounded : Icons.movie_outlined,
                title: 'No $scope in your watchlist yet',
                action: 'Find $scope',
                onPressed: () => context.go('${Routes.search}?scope=$scope'),
              )
            else if (showFooter &&
                (widget.isLoadingMore ||
                    widget.onLoadMore != null ||
                    widget.hasError))
              SliverToBoxAdapter(
                child: Center(
                  child: widget.isLoadingMore
                      ? const Padding(
                          padding: EdgeInsets.all(16),
                          child: CircularProgressIndicator(),
                        )
                      : TextButton(
                          onPressed: widget.onLoadMore ?? widget.onRefresh,
                          child: Text(
                            widget.hasError
                                ? 'Couldn’t update list. Retry'
                                : 'Load more',
                          ),
                        ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _section(
    BuildContext context, {
    required String title,
    required List<Entry> entries,
    bool finished = false,
  }) {
    final colors = AppColors.of(context);
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: Semantics(
            header: true,
            expanded: finished ? _expanded : null,
            child: InkWell(
              onTap: finished
                  ? () => setState(() => _expanded = !_expanded)
                  : null,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        children: [
                          Text(
                            title,
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 18,
                                  letterSpacing: -0.3,
                                ),
                          ),
                          Text(
                            '${entries.length}',
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(color: colors.iconMuted),
                          ),
                        ],
                      ),
                    ),
                    if (finished)
                      AnimatedRotation(
                        duration: const Duration(milliseconds: 180),
                        turns: _expanded ? 0 : -0.25,
                        child: Icon(
                          Icons.expand_more_rounded,
                          color: colors.iconMuted,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (!finished || _expanded)
          SliverList.builder(
            itemCount: entries.length,
            itemBuilder: (context, index) {
              final entry = entries[index];
              return HomeAnimeCard(
                key: ValueKey(entry.media?.id),
                data: entry,
                isManga: widget.isManga,
                completed: widget.isManga && finished,
                onMarkProgress: (next) => widget.onMarkProgress(entry, next),
              );
            },
          ),
      ],
    );
  }
}

class HomeMessage extends StatelessWidget {
  const HomeMessage({
    super.key,
    required this.icon,
    required this.title,
    this.action,
    this.onPressed,
  });

  final IconData icon;
  final String title;
  final String? action;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return SliverFillRemaining(
      hasScrollBody: false,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircleAvatar(
              radius: 30,
              backgroundColor: colors.surfaceAlt,
              child: Icon(icon, size: 28, color: colors.accent),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (action != null) ...[
              const SizedBox(height: 8),
              TextButton(onPressed: onPressed, child: Text(action!)),
            ],
          ],
        ),
      ),
    );
  }
}
