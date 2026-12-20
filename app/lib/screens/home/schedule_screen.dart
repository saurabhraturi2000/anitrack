import 'package:anitrack/screens/home/provider/home_state_provider.dart';
import 'package:anitrack/screens/media/media_detail_data.dart';
import 'package:anitrack/utils/api_service.dart';
import 'package:anitrack/utils/app_colors.dart';
import 'package:anitrack/utils/graphql.dart';
import 'package:anitrack/utils/routes.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class ScheduleEpisode {
  const ScheduleEpisode({
    required this.id,
    required this.mediaId,
    required this.episode,
    required this.airingAt,
    required this.title,
    required this.totalEpisodes,
    required this.format,
    required this.imageUrl,
    required this.progress,
    required this.status,
  });

  final int id;
  final int mediaId;
  final int episode;
  final DateTime airingAt;
  final String title;
  final int? totalEpisodes;
  final String? format;
  final String? imageUrl;
  final int progress;
  final String? status;

  bool get isPremiere => episode == 1;
  bool get isFinale =>
      totalEpisodes != null && totalEpisodes! > 0 && episode == totalEpisodes;
  bool get isWatched => progress >= episode;

  factory ScheduleEpisode.fromJson(Map<String, dynamic> json) {
    final media = asMap(json['media']);
    final cover = asMap(media['coverImage']);
    final entry = asMap(media['mediaListEntry']);
    final epoch = asInt(json['airingAt']) ?? 0;
    return ScheduleEpisode(
      id: asInt(json['id']) ?? 0,
      mediaId: asInt(json['mediaId']) ?? asInt(media['id']) ?? 0,
      episode: asInt(json['episode']) ?? 1,
      airingAt: DateTime.fromMillisecondsSinceEpoch(epoch * 1000).toLocal(),
      title: mediaTitle(media),
      totalEpisodes: asInt(media['episodes']),
      format: nonEmpty(media['format']),
      imageUrl: nonEmpty(media['bannerImage']) ?? nonEmpty(cover['large']),
      progress: asInt(entry['progress']) ?? 0,
      status: nonEmpty(entry['status']),
    );
  }
}

final userScheduleProvider =
    FutureProvider.family<List<ScheduleEpisode>, (int, int, bool)>((
      ref,
      params,
    ) async {
      final (start, end, userOnly) = params;
      List<int>? mediaIds;
      if (userOnly) {
        final collection = await ref.watch(currentAnimesProvider.future);
        final ids = <int>{};
        for (final entries in collection.values) {
          for (final entry in entries) {
            final id = entry.media?.id;
            if (id != null) ids.add(id);
          }
        }
        if (ids.isEmpty) return const <ScheduleEpisode>[];
        mediaIds = ids.toList();
      }

      final data = await ApiService.instance.request(
        GqlQuery.userAiringSchedule,
        {'mediaIds': ?mediaIds, 'start': start, 'end': end},
        const Duration(minutes: 2),
      );
      final page = asMap(data['Page']);
      return asMapList(
        page['airingSchedules'],
      ).map(ScheduleEpisode.fromJson).toList();
    });

class ScheduleScreen extends ConsumerStatefulWidget {
  const ScheduleScreen({super.key, this.initialDate, this.userOnly = true});

  final DateTime? initialDate;
  final bool userOnly;

  @override
  ConsumerState<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends ConsumerState<ScheduleScreen> {
  late DateTime _weekStart;
  late DateTime _selectedDay;
  final Set<int> _savingIds = <int>{};
  final Map<DateTime, GlobalKey> _dayKeys = <DateTime, GlobalKey>{};

  GlobalKey _keyForDay(DateTime day) =>
      _dayKeys.putIfAbsent(day, GlobalKey.new);

  void _selectDay(DateTime day) {
    setState(() => _selectedDay = day);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _dayKeys[day]?.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          alignment: 0,
        );
      }
    });
  }

  DateTime get _today {
    final now = widget.initialDate ?? DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  static DateTime _mondayOf(DateTime date) {
    final day = DateTime(date.year, date.month, date.day);
    return day.subtract(Duration(days: day.weekday - DateTime.monday));
  }

  @override
  void initState() {
    super.initState();
    _selectedDay = _today;
    _weekStart = _mondayOf(_selectedDay);
  }

  (int, int, bool) get _weekRange {
    final start = _weekStart.millisecondsSinceEpoch ~/ 1000;
    final end =
        _weekStart.add(const Duration(days: 7)).millisecondsSinceEpoch ~/ 1000;
    return (start, end, widget.userOnly);
  }

  void _shiftWeek(int weeks) {
    setState(() {
      _weekStart = _weekStart.add(Duration(days: 7 * weeks));
      _selectedDay = _weekStart;
    });
  }

  void _jumpToToday() {
    setState(() {
      _selectedDay = _today;
      _weekStart = _mondayOf(_today);
    });
  }

  Future<void> _markWatched(ScheduleEpisode item) async {
    if (_savingIds.contains(item.id)) return;
    setState(() => _savingIds.add(item.id));
    try {
      final total = item.totalEpisodes;
      final nextStatus = total != null && total > 0 && item.episode >= total
          ? 'COMPLETED'
          : (item.status == null || item.status == 'PLANNING'
                ? 'CURRENT'
                : null);
      await ApiService.instance.request(GqlQuery.saveMediaListEntry, {
        'mediaId': item.mediaId,
        'progress': item.episode,
        'status': ?nextStatus,
      });
      ApiService.instance.invalidateCacheContaining('UserAiringSchedule');
      ApiService.instance.invalidateCacheContaining('MediaListCollection');
      ref.invalidate(userScheduleProvider(_weekRange));
      ref.invalidate(currentAnimesProvider);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      if (mounted) setState(() => _savingIds.remove(item.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final range = _weekRange;
    final scheduleAsync = ref.watch(userScheduleProvider(range));
    final days = List<DateTime>.generate(
      7,
      (i) => _weekStart.add(Duration(days: i)),
    );

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.background,
        scrolledUnderElevation: 0,
        leading: IconButton(
          tooltip: 'Back',
          onPressed: () =>
              context.canPop() ? context.pop() : context.go(Routes.home),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _monthName(_selectedDay.month),
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
            Text(
              widget.userOnly ? 'My Anime' : 'All Anime',
              style: Theme.of(
                context,
              ).textTheme.labelSmall?.copyWith(color: colors.textMuted),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Today',
            onPressed: _jumpToToday,
            icon: Container(
              width: 26,
              height: 26,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: Theme.of(context).colorScheme.onSurface,
                  width: 1.6,
                ),
              ),
              child: Text(
                '${_today.day}',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  height: 1,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 8, 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                IconButton(
                  tooltip: 'Previous week',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _shiftWeek(-1),
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
                IconButton(
                  tooltip: 'Next week',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _shiftWeek(1),
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
              ],
            ),
          ),
          Expanded(
            child: scheduleAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(error.toString(), textAlign: TextAlign.center),
                      const SizedBox(height: 12),
                      OutlinedButton(
                        onPressed: () =>
                            ref.invalidate(userScheduleProvider(range)),
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              ),
              data: (episodes) {
                final byDay = <DateTime, List<ScheduleEpisode>>{
                  for (final day in days) day: <ScheduleEpisode>[],
                };
                for (final ep in episodes) {
                  final key = DateTime(
                    ep.airingAt.year,
                    ep.airingAt.month,
                    ep.airingAt.day,
                  );
                  byDay[key]?.add(ep);
                }

                return Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      child: _WeekStrip(
                        days: days,
                        today: _today,
                        selectedDay: _selectedDay,
                        counts: {
                          for (final entry in byDay.entries)
                            entry.key: entry.value.length,
                        },
                        onSelect: _selectDay,
                      ),
                    ),
                    Expanded(
                      child: SingleChildScrollView(
                        padding: EdgeInsets.fromLTRB(
                          16,
                          4,
                          16,
                          MediaQuery.paddingOf(context).bottom + 24,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (final day in days) ...[
                              KeyedSubtree(
                                key: _keyForDay(day),
                                child: _DaySection(
                                  day: day,
                                  isToday: _sameDay(day, _today),
                                  episodes:
                                      byDay[day] ?? const <ScheduleEpisode>[],
                                  savingIds: _savingIds,
                                  onMarkWatched: _markWatched,
                                ),
                              ),
                              const SizedBox(height: 20),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}

class _WeekStrip extends StatelessWidget {
  const _WeekStrip({
    required this.days,
    required this.today,
    required this.selectedDay,
    required this.counts,
    required this.onSelect,
  });

  final List<DateTime> days;
  final DateTime today;
  final DateTime selectedDay;
  final Map<DateTime, int> counts;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.divider),
      ),
      child: Row(
        children: [
          for (final day in days)
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => onSelect(day),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: _sameDay(day, selectedDay)
                        ? colors.surfaceAlt
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                    border: _sameDay(day, today)
                        ? Border.all(color: colors.accent, width: 1.4)
                        : null,
                  ),
                  child: Column(
                    children: [
                      Text(
                        _shortWeekday(day.weekday),
                        style: textTheme.labelSmall?.copyWith(
                          color: _sameDay(day, selectedDay)
                              ? Theme.of(context).colorScheme.onSurface
                              : colors.textMuted,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${day.day}',
                        style: textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: _sameDay(day, selectedDay)
                              ? Theme.of(context).colorScheme.onSurface
                              : colors.textMuted,
                        ),
                      ),
                      Text(
                        _shortMonth(day.month),
                        style: textTheme.labelSmall?.copyWith(
                          fontSize: 10,
                          color: colors.textMuted,
                        ),
                      ),
                      const SizedBox(height: 4),
                      if ((counts[day] ?? 0) > 0)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: colors.accent.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '${counts[day]}',
                            style: textTheme.labelSmall?.copyWith(
                              fontSize: 10,
                              color: colors.accent,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        )
                      else
                        const SizedBox(height: 14),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}

class _DaySection extends StatelessWidget {
  const _DaySection({
    required this.day,
    required this.isToday,
    required this.episodes,
    required this.savingIds,
    required this.onMarkWatched,
  });

  final DateTime day;
  final bool isToday;
  final List<ScheduleEpisode> episodes;
  final Set<int> savingIds;
  final ValueChanged<ScheduleEpisode> onMarkWatched;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final heading =
        '${_fullWeekday(day.weekday)}, ${day.day} ${_shortMonth(day.month)}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (isToday) ...[
              Container(
                width: 3,
                height: 18,
                margin: const EdgeInsets.only(right: 8),
                decoration: BoxDecoration(
                  color: colors.accent,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ],
            Text(
              heading,
              style: textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: episodes.isEmpty ? colors.textMuted : null,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (episodes.isEmpty)
          Text(
            'No items found for this date. Maybe try another day?',
            style: textTheme.bodySmall?.copyWith(color: colors.textMuted),
          )
        else
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: episodes.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 12,
              mainAxisSpacing: 14,
              childAspectRatio: 1.12,
            ),
            itemBuilder: (context, index) {
              final ep = episodes[index];
              return _EpisodeGridCard(
                episode: ep,
                isSaving: savingIds.contains(ep.id),
                onMarkWatched: () => onMarkWatched(ep),
              );
            },
          ),
      ],
    );
  }
}

class _EpisodeGridCard extends StatelessWidget {
  const _EpisodeGridCard({
    required this.episode,
    required this.isSaving,
    required this.onMarkWatched,
  });

  final ScheduleEpisode episode;
  final bool isSaving;
  final VoidCallback onMarkWatched;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final tagLabel = episode.isFinale
        ? 'New Finale'
        : episode.isPremiere
        ? 'Premiere'
        : 'New';
    final tagColor = episode.isFinale ? colors.accent : const Color(0xFF3DB6FF);

    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => context.push('${Routes.animeDetail}/${episode.mediaId}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (episode.imageUrl != null)
                    Image.network(
                      episode.imageUrl!,
                      fit: BoxFit.cover,
                      gaplessPlayback: true,
                      errorBuilder: (_, _, _) =>
                          ColoredBox(color: colors.surface),
                    )
                  else
                    ColoredBox(color: colors.surface),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.65),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    left: 6,
                    bottom: 6,
                    right: 6,
                    child: Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      children: [
                        _OverlayPill(label: tagLabel, dotColor: tagColor),
                        _OverlayPill(label: _formatTime(episode.airingAt)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      episode.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      'Ep ${episode.episode}'
                      '${episode.totalEpisodes != null ? ' / ${episode.totalEpisodes}' : ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.labelSmall?.copyWith(
                        color: colors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: episode.isWatched ? 'Watched' : 'Mark watched',
                visualDensity: VisualDensity.compact,
                iconSize: 20,
                onPressed: (isSaving || episode.isWatched)
                    ? null
                    : onMarkWatched,
                icon: isSaving
                    ? SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: colors.accent,
                        ),
                      )
                    : Icon(
                        Icons.check_rounded,
                        color: episode.isWatched
                            ? colors.accent
                            : colors.iconMuted,
                      ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _OverlayPill extends StatelessWidget {
  const _OverlayPill({required this.label, this.dotColor});

  final String label;
  final Color? dotColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dotColor != null) ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: dotColor,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: Colors.white,
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

String _formatTime(DateTime dt) {
  final hour12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
  final minute = dt.minute.toString().padLeft(2, '0');
  final period = dt.hour >= 12 ? 'pm' : 'am';
  return '$hour12:$minute$period';
}

const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

const _shortMonths = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

const _shortWeekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _fullWeekdays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

String _monthName(int month) => _months[(month - 1).clamp(0, 11)];
String _shortMonth(int month) => _shortMonths[(month - 1).clamp(0, 11)];
String _shortWeekday(int weekday) => _shortWeekdays[(weekday - 1).clamp(0, 6)];
String _fullWeekday(int weekday) => _fullWeekdays[(weekday - 1).clamp(0, 6)];
