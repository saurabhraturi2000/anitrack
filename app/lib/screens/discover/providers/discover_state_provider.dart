import 'package:anitrack/models/media_model.dart';
import 'package:anitrack/utils/api_service.dart';
import 'package:anitrack/utils/graphql.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _discoverCacheTtl = Duration(minutes: 5);

final discoverAnimeProvider = FutureProvider<Map<String, MediaModel>>((ref) async {
  final now = DateTime.now();
  final currentSeason = _seasonForMonth(now.month);
  final nextSeasonInfo = _nextSeason(now);

  final data = await ApiService.instance.request(
    GqlQuery.discoverAnimeSections,
    {
      'currentSeason': currentSeason,
      'currentYear': now.year,
      'nextSeason': nextSeasonInfo.$1,
      'nextYear': nextSeasonInfo.$2,
    },
    _discoverCacheTtl,
  );

  return {
    'trendingAnime': MediaModel.fromJson(_safePage(data, 'trending')),
    'popularAnime': MediaModel.fromJson(_safePage(data, 'popular')),
    'releasesAnime': MediaModel.fromJson(_safePage(data, 'releases')),
    'upcomingAnime': MediaModel.fromJson(_safePage(data, 'upcoming')),
  };
});

final discoverMangaProvider = FutureProvider<Map<String, MediaModel>>((ref) async {
  final data = await ApiService.instance.request(
    GqlQuery.discoverMangaSections,
    const {},
    _discoverCacheTtl,
  );

  return {
    'trendingManga': MediaModel.fromJson(_safePage(data, 'trending')),
    'popularManga': MediaModel.fromJson(_safePage(data, 'popular')),
    'releasesManga': MediaModel.fromJson(_safePage(data, 'releases')),
  };
});

Map<String, dynamic> _safePage(Map<String, dynamic> data, String key) {
  final page = data[key];
  if (page is Map<String, dynamic>) return page;
  return const <String, dynamic>{'media': <dynamic>[]};
}

String _seasonForMonth(int month) {
  if (month >= 1 && month <= 3) return 'WINTER';
  if (month >= 4 && month <= 6) return 'SPRING';
  if (month >= 7 && month <= 9) return 'SUMMER';
  return 'FALL';
}

(String, int) _nextSeason(DateTime now) {
  final current = _seasonForMonth(now.month);
  switch (current) {
    case 'WINTER':
      return ('SPRING', now.year);
    case 'SPRING':
      return ('SUMMER', now.year);
    case 'SUMMER':
      return ('FALL', now.year);
    default:
      return ('WINTER', now.year + 1);
  }
}
