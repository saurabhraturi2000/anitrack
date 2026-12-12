import 'package:anitrack/screens/home/provider/home_state_provider.dart';
import 'package:anitrack/screens/home/widgets/watchlist.dart';
import 'package:anitrack/utils/api_service.dart';
import 'package:anitrack/utils/graphql.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class CurrentAnimeView extends ConsumerWidget {
  const CurrentAnimeView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final anime = ref.watch(currentAnimesProvider);
    if (anime.isLoading && !anime.hasValue) {
      return const Center(child: CircularProgressIndicator());
    }

    // A save can finish after the user has switched to Manga.
    final container = ProviderScope.containerOf(context, listen: false);
    Future<void> refresh() async {
      ApiService.instance.invalidateCacheContaining('MediaListCollection');
      // The provider exposes refresh failures to the watchlist's retry state.
      await AsyncValue.guard(
        () => container.refresh(currentAnimesProvider.future),
      );
    }

    return Watchlist(
      isManga: false,
      releasing: anime.value?['releasing'] ?? const [],
      finished: anime.value?['finished'] ?? const [],
      hasError: anime.hasError,
      onRefresh: refresh,
      onMarkProgress: (entry, next) async {
        final total = entry.media?.episodes ?? 0;
        await ApiService.instance.request(GqlQuery.saveMediaListEntry, {
          'mediaId': entry.media!.id,
          'progress': next,
          'status': total > 0 && next >= total ? 'COMPLETED' : 'CURRENT',
        });
        await refresh();
      },
    );
  }
}
