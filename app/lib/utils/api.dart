import 'package:anitrack/utils/api_service.dart';
import 'package:anitrack/utils/graphql.dart';

Future<List<dynamic>> getTrendingAnime() async {
  try {
    final data = await ApiService.instance.request(
      GqlQuery.discoverAnimeSections,
      const {
        'currentSeason': 'SPRING',
        'currentYear': 2026,
        'nextSeason': 'SUMMER',
        'nextYear': 2026,
      },
      const Duration(minutes: 5),
    );
    final trending = data['trending'] as Map<String, dynamic>?;
    return trending?['media'] as List<dynamic>? ?? const [];
  } catch (_) {
    return const [];
  }
}
