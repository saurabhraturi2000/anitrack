Map<String, dynamic> asMap(Object? value) =>
    value is Map ? Map<String, dynamic>.from(value) : const <String, dynamic>{};

List<Map<String, dynamic>> asMapList(Object? value) => value is List
    ? value.whereType<Map>().map(Map<String, dynamic>.from).toList()
    : const <Map<String, dynamic>>[];

int? asInt(Object? value) => value is num ? value.toInt() : null;

String? nonEmpty(Object? value) {
  final text = value?.toString().trim();
  return (text == null || text.isEmpty) ? null : text;
}

String mediaTitle(Map<String, dynamic> media) {
  final title = asMap(media['title']);
  return nonEmpty(title['english']) ?? nonEmpty(title['romaji']) ?? 'Untitled';
}

int? mediaYear(Map<String, dynamic> media) =>
    asInt(media['seasonYear']) ?? asInt(asMap(media['startDate'])['year']);

String titleCaseEnum(String value) => value
    .split('_')
    .where((part) => part.isNotEmpty)
    .map((part) => part[0] + part.substring(1).toLowerCase())
    .join(' ');

String formatLabel(String? format) {
  switch (format) {
    case null:
      return '';
    case 'TV':
    case 'OVA':
    case 'ONA':
      return format;
    case 'NOVEL':
      return 'Light Novel';
    default:
      return titleCaseEnum(format);
  }
}

String listStatusLabel(String? status, {required bool isManga}) {
  switch (status) {
    case 'CURRENT':
      return isManga ? 'Reading' : 'Watching';
    case 'REPEATING':
      return isManga ? 'Rereading' : 'Rewatching';
    case null:
      return 'Add to list';
    default:
      return titleCaseEnum(status);
  }
}

String mediaStatusLabel(String? status) {
  switch (status) {
    case 'RELEASING':
      return 'Releasing';
    case 'NOT_YET_RELEASED':
      return 'Not yet released';
    case null:
      return '';
    default:
      return titleCaseEnum(status);
  }
}

String compactCount(int value) {
  if (value >= 1000000) {
    return '${(value / 1000000).toStringAsFixed(value >= 10000000 ? 0 : 1)}M';
  }
  if (value >= 1000) {
    return '${(value / 1000).toStringAsFixed(value >= 10000 ? 0 : 1)}K';
  }
  return '$value';
}

String timeUntil(int epochSeconds, {DateTime? now}) {
  final target = DateTime.fromMillisecondsSinceEpoch(epochSeconds * 1000);
  final diff = target.difference(now ?? DateTime.now());
  if (diff.isNegative) return 'now';
  if (diff.inDays > 0) return '${diff.inDays}d ${diff.inHours % 24}h';
  if (diff.inHours > 0) return '${diff.inHours}h ${diff.inMinutes % 60}m';
  return '${diff.inMinutes.clamp(1, 59)}m';
}

String cleanDescription(String input) => input
    .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
    .replaceAll(RegExp(r'<[^>]*>'), '')
    .replaceAll('&quot;', '"')
    .replaceAll('&#039;', "'")
    .replaceAll('&amp;', '&')
    .replaceAll(RegExp(r'\n{3,}'), '\n\n')
    .trim();

/// Parses AniList streaming episode titles such as "Episode 12 - The Title".
(int?, String) parseEpisodeTitle(String raw) {
  final match = RegExp(
    r'^\s*Episode\s+(\d+)\s*[-:–]?\s*(.*)$',
    caseSensitive: false,
  ).firstMatch(raw);
  if (match == null) return (null, raw.trim());
  final number = int.tryParse(match.group(1)!);
  final title = match.group(2)!.trim();
  return (number, title.isEmpty ? 'Episode $number' : title);
}
