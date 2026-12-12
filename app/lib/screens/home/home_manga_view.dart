import 'package:anitrack/screens/home/provider/home_state_provider.dart';
import 'package:anitrack/screens/home/widgets/watchlist.dart';
import 'package:anitrack/utils/api_service.dart';
import 'package:anitrack/utils/graphql.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class CurrentMangaView extends ConsumerWidget {
  const CurrentMangaView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feed = ref.watch(currentMangaFeedProvider);
    final notifier = ref.read(currentMangaFeedProvider.notifier);
    if (!feed.hasLoadedAnything &&
        (feed.isInitialLoading || feed.isLoadingMore)) {
      return const Center(child: CircularProgressIndicator());
    }

    return Watchlist(
      isManga: true,
      releasing: feed.releasingEntries,
      finished: feed.finishedEntries,
      hasError: feed.errorMessage != null,
      isLoadingMore: feed.isLoadingMore,
      onLoadMore: feed.hasMore ? notifier.loadMore : null,
      onRefresh: notifier.refresh,
      onMarkProgress: (entry, next) async {
        final total = entry.media?.chapters ?? 0;
        await ApiService.instance.request(GqlQuery.saveMediaListEntry, {
          'mediaId': entry.media!.id,
          'progress': next,
          'status': total > 0 && next >= total ? 'COMPLETED' : 'CURRENT',
        });
        await notifier.refresh();
      },
    );
  }
}
