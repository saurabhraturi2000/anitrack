import 'package:anitrack/models/media_model.dart';
import 'package:anitrack/utils/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

enum ReleaseFilter { all, series, movie }

class DiscoverReleaseSection extends StatefulWidget {
  const DiscoverReleaseSection({
    super.key,
    required this.data,
    this.detailRouteBasePath,
    this.filters = const [
      ReleaseFilter.all,
      ReleaseFilter.series,
      ReleaseFilter.movie,
    ],
    this.seriesLabel = 'TV',
    this.movieLabel = 'Movie',
  });

  final MediaModel data;
  final String? detailRouteBasePath;
  final List<ReleaseFilter> filters;
  final String seriesLabel;
  final String movieLabel;

  @override
  State<DiscoverReleaseSection> createState() => _DiscoverReleaseSectionState();
}

class _DiscoverReleaseSectionState extends State<DiscoverReleaseSection> {
  ReleaseFilter _selected = ReleaseFilter.all;

  List<Media> get _filtered {
    final items = widget.data.media ?? const <Media>[];
    switch (_selected) {
      case ReleaseFilter.all:
        return items;
      case ReleaseFilter.series:
        return items
            .where(
              (m) =>
                  m.format == 'TV' ||
                  m.format == 'TV_SHORT' ||
                  m.format == 'ONA' ||
                  m.format == 'OVA' ||
                  m.format == 'SPECIAL' ||
                  m.format == 'MANGA' ||
                  m.format == 'NOVEL' ||
                  m.format == null,
            )
            .toList();
      case ReleaseFilter.movie:
        return items
            .where((m) => m.format == 'MOVIE' || m.format == 'ONE_SHOT')
            .toList();
    }
  }

  String _labelFor(ReleaseFilter filter) {
    switch (filter) {
      case ReleaseFilter.all:
        return 'All';
      case ReleaseFilter.series:
        return widget.seriesLabel;
      case ReleaseFilter.movie:
        return widget.movieLabel;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final items = _filtered;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 36,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            scrollDirection: Axis.horizontal,
            itemCount: widget.filters.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final filter = widget.filters[index];
              final active = filter == _selected;
              return GestureDetector(
                onTap: () => setState(() => _selected = filter),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: active ? colors.accent : colors.surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: active ? colors.accent : colors.divider,
                    ),
                  ),
                  child: Text(
                    _labelFor(filter),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: active ? colors.actionText : colors.textMuted,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: 168,
          child: items.isEmpty
              ? Center(
                  child: Text(
                    'No releases',
                    style: TextStyle(color: colors.textMuted),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  scrollDirection: Axis.horizontal,
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 12),
                  itemBuilder: (context, index) {
                    return DiscoverReleaseCard(
                      media: items[index],
                      detailRouteBasePath: widget.detailRouteBasePath,
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class DiscoverReleaseCard extends StatelessWidget {
  const DiscoverReleaseCard({
    super.key,
    required this.media,
    this.detailRouteBasePath,
    this.width = 240,
  });

  final Media media;
  final String? detailRouteBasePath;
  final double width;

  bool get _isNew {
    final start = media.startDate;
    if (start?.year == null || start?.month == null || start?.day == null) {
      return media.status == Status.RELEASING;
    }
    final date = DateTime(start!.year!, start.month!, start.day!);
    return DateTime.now().difference(date).inDays.abs() <= 14;
  }

  String? get _whenLabel {
    final airingAt = media.nextAiringEpisode?.airingAt;
    if (airingAt != null) {
      final airDate = DateTime.fromMillisecondsSinceEpoch(
        airingAt * 1000,
        isUtc: true,
      ).toLocal();
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final airDay = DateTime(airDate.year, airDate.month, airDate.day);
      final diff = airDay.difference(today).inDays;
      if (diff == 0) return 'Today';
      if (diff == 1) return 'Tomorrow';
      if (diff > 1 && diff < 7) return 'In $diff days';
    }

    final start = media.startDate;
    if (start?.year != null && start?.month != null && start?.day != null) {
      final date = DateTime(start!.year!, start.month!, start.day!);
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final startDay = DateTime(date.year, date.month, date.day);
      final diff = startDay.difference(today).inDays;
      if (diff == 0) return 'Today';
      if (diff == 1) return 'Tomorrow';
      if (diff > 1 && diff < 7) return 'In $diff days';
      if (diff < 0 && diff > -7) return 'This week';
    }
    return null;
  }

  String get _subtitle {
    final episode = media.nextAiringEpisode?.episode;
    if (episode != null) {
      final total = media.episodes;
      final epLabel = total != null ? 'E$episode/$total' : 'E$episode';
      return epLabel;
    }
    if (media.format != null && media.episodes != null) {
      return '${_prettyFormat(media.format!)} · ${media.episodes} eps';
    }
    if (media.format != null) return _prettyFormat(media.format!);
    if (media.episodes != null) return '${media.episodes} eps';
    return media.status?.name.replaceAll('_', ' ') ?? '';
  }

  String _prettyFormat(String format) {
    switch (format) {
      case 'TV_SHORT':
        return 'TV Short';
      case 'ONE_SHOT':
        return 'One Shot';
      default:
        return format.replaceAll('_', ' ');
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final imageUrl = media.bannerImage ?? media.coverImage?.large;
    final when = _whenLabel;

    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: (detailRouteBasePath != null && media.id != null)
          ? () => context.push('$detailRouteBasePath/${media.id}')
          : null,
      child: SizedBox(
        width: width,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: imageUrl == null
                          ? ColoredBox(color: colors.surface)
                          : Image.network(
                              imageUrl,
                              fit: BoxFit.cover,
                              cacheWidth: (width *
                                      MediaQuery.devicePixelRatioOf(context))
                                  .round(),
                              gaplessPlayback: true,
                              errorBuilder: (_, _, _) =>
                                  ColoredBox(color: colors.surface),
                            ),
                    ),
                  ),
                  Positioned(
                    left: 10,
                    bottom: 10,
                    child: Row(
                      children: [
                        if (_isNew)
                          _Badge(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 6,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    color: colors.accent,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 5),
                                const Text(
                                  'New',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        if (_isNew && when != null) const SizedBox(width: 6),
                        if (when != null)
                          _Badge(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.calendar_today_outlined,
                                  size: 11,
                                  color: Colors.white70,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  when,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              media.displayTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 2),
            Text(
              _subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                color: colors.textMuted,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.62),
        borderRadius: BorderRadius.circular(20),
      ),
      child: child,
    );
  }
}
