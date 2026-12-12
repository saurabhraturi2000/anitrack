import 'package:anitrack/models/collection_model.dart';
import 'package:anitrack/utils/app_colors.dart';
import 'package:anitrack/utils/routes.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

extension WatchlistEntry on Entry {
  int total(bool isManga) => (isManga ? media?.chapters : media?.episodes) ?? 0;

  VoidCallback? openDetails(BuildContext context, bool isManga) {
    final id = media?.id;
    if (id == null) return null;
    final route = isManga ? Routes.mangaDetail : Routes.animeDetail;
    return () => context.push('$route/$id');
  }
}

class HomeAnimeCard extends StatefulWidget {
  const HomeAnimeCard({
    super.key,
    required this.data,
    required this.isManga,
    required this.onMarkProgress,
    this.completed = false,
  });

  final Entry data;
  final bool isManga;
  final bool completed;
  final Future<void> Function(int nextProgress) onMarkProgress;

  @override
  State<HomeAnimeCard> createState() => _HomeAnimeCardState();
}

class _HomeAnimeCardState extends State<HomeAnimeCard> {
  bool _saving = false;

  Future<void> _markProgress(int next) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await widget.onMarkProgress(next);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Couldn’t save progress. Please try again.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final text = Theme.of(context).textTheme;
    final entry = widget.data;
    final progress = entry.progress ?? 0;
    final total = entry.total(widget.isManga);
    final airing = widget.isManga ? null : entry.media?.nextAiringEpisode;
    // The release schedule determines availability, not series completion.
    final next = airing?.episode;
    final aired = next != null && next > 0 ? next - 1 : null;
    final displayTotal = total > 0 ? total : aired;
    final fraction = displayTotal != null && displayTotal > 0
        ? (progress / displayTotal).clamp(0.0, 1.0)
        : null;
    final complete = widget.completed || (total > 0 && progress >= total);
    final caughtUp = aired != null && progress >= aired;
    final unit = widget.isManga ? 'chapter' : 'episode';
    final progressText =
        '$progress / ${displayTotal ?? '?'} $unit${displayTotal == 1 ? '' : 's'}';

    return InkWell(
      onTap: entry.openDetails(context, widget.isManga),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        child: Row(
          children: [
            WatchlistCover(
              entry: entry,
              isManga: widget.isManga,
              width: 82,
              height: 116,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 108),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      entry.media?.displayTitle ?? 'Untitled',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: text.titleSmall?.copyWith(
                        fontSize: 15,
                        height: 1.32,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (airing?.episode != null && !complete)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          'Ep ${airing!.episode} · ${_airDate(context, airing.airingAt)}',
                          style: text.bodySmall?.copyWith(
                            color: colors.iconMuted,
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
                              if (!widget.isManga || !complete) ...[
                                ExcludeSemantics(
                                  excluding: fraction == null,
                                  child: LinearProgressIndicator(
                                    value: fraction ?? 0,
                                    minHeight: 3,
                                    borderRadius: BorderRadius.circular(3),
                                    backgroundColor: colors.surfaceAlt,
                                    color: colors.accent,
                                  ),
                                ),
                                const SizedBox(height: 6),
                              ],
                              Text(
                                caughtUp && !complete
                                    ? '$progressText · Caught up'
                                    : progressText,
                                style: text.bodySmall?.copyWith(
                                  color: colors.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        if (complete || caughtUp)
                          Tooltip(
                            message: complete ? 'Completed' : 'Caught up',
                            child: Icon(
                              Icons.done_all_rounded,
                              color: colors.accent,
                              size: 22,
                            ),
                          )
                        else if (entry.media?.id != null)
                          _progressButton(progress + 1),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _progressButton(int next) {
    final colors = AppColors.of(context);
    return IconButton(
      onPressed: _saving ? null : () => _markProgress(next),
      tooltip: widget.isManga
          ? 'Mark chapter $next as read'
          : 'Mark episode $next as watched',
      iconSize: 34,
      padding: const EdgeInsets.all(7),
      icon: CircleAvatar(
        radius: 17,
        backgroundColor: colors.accent.withValues(alpha: 0.13),
        foregroundColor: colors.accent,
        child: _saving
            ? const SizedBox.square(
                dimension: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.add_rounded, size: 21),
      ),
    );
  }

  String _airDate(BuildContext context, int? seconds) {
    if (seconds == null) return 'Date TBA';
    final date = DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
    final now = DateTime.now();
    final day = DateUtils.isSameDay(date, now)
        ? 'Today'
        : DateUtils.isSameDay(date, DateUtils.addDaysToDate(now, 1))
        ? 'Tomorrow'
        : MaterialLocalizations.of(context).formatShortMonthDay(date);
    return '$day, ${TimeOfDay.fromDateTime(date).format(context)}';
  }
}

class WatchlistCover extends StatelessWidget {
  const WatchlistCover({
    super.key,
    required this.entry,
    required this.isManga,
    required this.width,
    required this.height,
  });

  final Entry entry;
  final bool isManga;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final url = entry.media?.coverImage?.large;
    final placeholder = Icon(
      isManga ? Icons.menu_book_rounded : Icons.movie_outlined,
      color: colors.iconMuted,
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(13),
      child: Container(
        width: width,
        height: height,
        color: colors.surface,
        child: url == null || url.isEmpty
            ? placeholder
            : Image.network(
                url,
                fit: BoxFit.cover,
                cacheWidth: (width * MediaQuery.devicePixelRatioOf(context))
                    .round(),
                excludeFromSemantics: true,
                errorBuilder: (_, _, _) => placeholder,
              ),
      ),
    );
  }
}
