import 'dart:async';

import 'package:anitrack/models/collection_model.dart';
import 'package:anitrack/models/media_model.dart';
import 'package:anitrack/utils/api_service.dart';
import 'package:anitrack/utils/auth_provider.dart';
import 'package:anitrack/utils/graphql.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _watchlistCacheTtl = Duration(minutes: 2);

final currentAnimesProvider = FutureProvider<Map<String, List<Entry>>>((ref) async {
  final user = ref.watch(userProvider);
  if (user == null) {
    return const {'releasing': <Entry>[], 'finished': <Entry>[]};
  }

  final data = await ApiService.instance.request(
    GqlQuery.currentAnimes,
    {
      'userId': user.id,
      'type': 'ANIME',
      'status': 'CURRENT',
    },
    _watchlistCacheTtl,
  );

  final currentAnime = CollectionModel.fromJson(data);
  final releasingAnimes = <Entry>[];
  final finishedAnimes = <Entry>[];
  final now = DateTime.now();
  DateTime? nextRelease;

  for (final list in currentAnime.mediaListCollection?.lists ?? const <ListElement>[]) {
    for (final entry in list.entries ?? const <Entry>[]) {
      final status = entry.media?.status;
      if (status == Status.RELEASING) {
        releasingAnimes.add(entry);
        final seconds = entry.media?.nextAiringEpisode?.airingAt;
        if (seconds != null) {
          final release = DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
          if (release.isAfter(now) &&
              (nextRelease == null || release.isBefore(nextRelease))) {
            nextRelease = release;
          }
        }
      } else if (status == Status.FINISHED) {
        finishedAnimes.add(entry);
      }
    }
  }

  // Refresh the schedule once at the next release, without polling per card.
  if (ref.mounted && nextRelease != null) {
    final timer = Timer(nextRelease.difference(now), () {
      ApiService.instance.invalidateCacheContaining('MediaListCollection');
      ref.invalidateSelf();
    });
    ref.onDispose(timer.cancel);
  }

  return {
    'releasing': releasingAnimes,
    'finished': finishedAnimes,
  };
});

final currentMangasProvider = FutureProvider<Map<String, List<Entry>>>((ref) async {
  final user = ref.watch(userProvider);
  if (user == null) {
    return const {'releasing': <Entry>[], 'finished': <Entry>[]};
  }

  final data = await ApiService.instance.request(
    GqlQuery.currentAnimes,
    {
      'userId': user.id,
      'type': 'MANGA',
      'status': 'CURRENT',
    },
    _watchlistCacheTtl,
  );

  final currentManga = CollectionModel.fromJson(data);
  final releasingMangas = <Entry>[];
  final finishedMangas = <Entry>[];

  for (final list in currentManga.mediaListCollection?.lists ?? const <ListElement>[]) {
    for (final entry in list.entries ?? const <Entry>[]) {
      final status = entry.media?.status;
      if (status == Status.RELEASING) {
        releasingMangas.add(entry);
      } else if (status == Status.FINISHED) {
        finishedMangas.add(entry);
      }
    }
  }

  return {
    'releasing': releasingMangas,
    'finished': finishedMangas,
  };
});

class CurrentMangaFeedState {
  const CurrentMangaFeedState({
    this.releasingEntries = const <Entry>[],
    this.finishedEntries = const <Entry>[],
    this.phase = MangaLoadPhase.releasing,
    this.page = 0,
    this.hasMore = true,
    this.isInitialLoading = false,
    this.isLoadingMore = false,
    this.errorMessage,
  });

  final List<Entry> releasingEntries;
  final List<Entry> finishedEntries;
  final MangaLoadPhase phase;
  final int page;
  final bool hasMore;
  final bool isInitialLoading;
  final bool isLoadingMore;
  final String? errorMessage;

  CurrentMangaFeedState copyWith({
    List<Entry>? releasingEntries,
    List<Entry>? finishedEntries,
    MangaLoadPhase? phase,
    int? page,
    bool? hasMore,
    bool? isInitialLoading,
    bool? isLoadingMore,
    String? errorMessage,
    bool clearError = false,
  }) {
    return CurrentMangaFeedState(
      releasingEntries: releasingEntries ?? this.releasingEntries,
      finishedEntries: finishedEntries ?? this.finishedEntries,
      phase: phase ?? this.phase,
      page: page ?? this.page,
      hasMore: hasMore ?? this.hasMore,
      isInitialLoading: isInitialLoading ?? this.isInitialLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

enum MangaLoadPhase { releasing, finished, done }

final currentMangaFeedProvider =
    NotifierProvider<CurrentMangaFeedNotifier, CurrentMangaFeedState>(
  CurrentMangaFeedNotifier.new,
);

class CurrentMangaFeedNotifier extends Notifier<CurrentMangaFeedState> {
  static const int _perPage = 15;

  @override
  CurrentMangaFeedState build() {
    ref.watch(userProvider);
    scheduleMicrotask(_loadInitial);
    return const CurrentMangaFeedState(isInitialLoading: true);
  }

  Future<void> _loadInitial({bool forceRefresh = false}) async {
    if (!ref.mounted) return;
    final user = ref.read(userProvider);
    if (user == null) {
      state = const CurrentMangaFeedState(
        releasingEntries: <Entry>[],
        finishedEntries: <Entry>[],
        phase: MangaLoadPhase.done,
        hasMore: false,
      );
      return;
    }

    if (forceRefresh) {
      ApiService.instance.invalidateCacheContaining('CurrentMangaPage');
    }

    state = state.copyWith(
      isInitialLoading: true,
      clearError: true,
      releasingEntries: const <Entry>[],
      finishedEntries: const <Entry>[],
      phase: MangaLoadPhase.releasing,
      page: 0,
      hasMore: true,
    );

    try {
      state = state.copyWith(isInitialLoading: false);
      await loadMore();
    } catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(
        isInitialLoading: false,
        errorMessage: e.toString(),
      );
    }
  }

  Future<void> refresh() => _loadInitial(forceRefresh: true);

  Future<void> loadMore() async {
    if (!ref.mounted) return;
    if (state.isInitialLoading ||
        state.isLoadingMore ||
        state.phase == MangaLoadPhase.done) {
      return;
    }

    state = state.copyWith(isLoadingMore: true, clearError: true);
    try {
      await _loadNextPhasePage();
      if (!ref.mounted) return;
      state = state.copyWith(isLoadingMore: false);
    } catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(
        isLoadingMore: false,
        errorMessage: e.toString(),
      );
    }
  }

  Future<void> _loadNextPhasePage() async {
    if (!ref.mounted || state.phase == MangaLoadPhase.done) return;
    if (!state.hasMore) {
      await _switchToNextPhaseAndPrefetch();
      return;
    }

    final page = state.page + 1;
    final phase = state.phase;
    final status = phase == MangaLoadPhase.releasing ? 'CURRENT' : 'COMPLETED';

    final user = ref.read(userProvider);
    if (user == null) {
      state = state.copyWith(
        phase: MangaLoadPhase.done,
        hasMore: false,
      );
      return;
    }

    final data = await ApiService.instance.request(
      GqlQuery.currentMangaPage,
      {
        'userId': user.id,
        'page': page,
        'perPage': _perPage,
        'status': status,
      },
      _watchlistCacheTtl,
    );

    if (!ref.mounted) return;

    final pageData = data['Page'] as Map<String, dynamic>? ?? const {};
    final pageInfo = pageData['pageInfo'] as Map<String, dynamic>? ?? const {};
    final items = (pageData['mediaList'] as List<dynamic>? ?? const [])
        .whereType<Map>()
        .map((json) => Entry.fromJson(Map<String, dynamic>.from(json)))
        .toList(growable: false);

    final hasNextPage = pageInfo['hasNextPage'] == true;
    if (phase == MangaLoadPhase.releasing) {
      final filtered = items
          .where((manga) => manga.media?.status == Status.RELEASING)
          .toList(growable: false);
      state = state.copyWith(
        releasingEntries: [...state.releasingEntries, ...filtered],
        page: page,
        hasMore: hasNextPage,
      );
    } else {
      final filtered = items
          .where((manga) => manga.media?.status == Status.FINISHED)
          .toList(growable: false);
      state = state.copyWith(
        finishedEntries: [...state.finishedEntries, ...filtered],
        page: page,
        hasMore: hasNextPage,
      );
    }

    if (!hasNextPage) {
      await _switchToNextPhaseAndPrefetch();
    }
  }

  Future<void> _switchToNextPhaseAndPrefetch() async {
    if (!ref.mounted) return;
    if (state.phase == MangaLoadPhase.releasing) {
      state = state.copyWith(
        phase: MangaLoadPhase.finished,
        page: 0,
        hasMore: true,
      );
      await _loadNextPhasePage();
      return;
    }

    if (state.phase == MangaLoadPhase.finished) {
      state = state.copyWith(
        phase: MangaLoadPhase.done,
        page: 0,
        hasMore: false,
      );
    }
  }
}

extension CurrentMangaFeedViewState on CurrentMangaFeedState {
  bool get showFinishedSection =>
      phase != MangaLoadPhase.releasing || finishedEntries.isNotEmpty;

  bool get hasLoadedAnything =>
      releasingEntries.isNotEmpty || finishedEntries.isNotEmpty;
}
