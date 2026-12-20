import 'dart:ui' show ImageFilter;

import 'package:anitrack/screens/media/media_detail_data.dart';
import 'package:anitrack/utils/app_colors.dart';
import 'package:anitrack/utils/routes.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class MediaDetailActions {
  const MediaDetailActions({
    required this.onTrack,
    required this.onSetProgress,
    required this.onEditProgress,
    required this.onRate,
    required this.onOpenUrl,
  });

  final VoidCallback onTrack;
  final ValueChanged<int> onSetProgress;
  final VoidCallback onEditProgress;
  final ValueChanged<int> onRate;
  final ValueChanged<String> onOpenUrl;
}

class MediaDetailBody extends StatelessWidget {
  const MediaDetailBody({
    super.key,
    required this.media,
    required this.isManga,
    required this.isMutating,
    required this.actions,
  });

  final Map<String, dynamic> media;
  final bool isManga;
  final bool isMutating;
  final MediaDetailActions actions;

  @override
  Widget build(BuildContext context) {
    final entry = media['mediaListEntry'] == null
        ? null
        : asMap(media['mediaListEntry']);
    final description = cleanDescription(
      media['description']?.toString() ?? '',
    );
    final genres =
        (media['genres'] as List?)?.map((e) => e.toString()).toList() ??
        const <String>[];
    final relations = asMapList(asMap(media['relations'])['edges']);
    final seasons = _seasonEntries(relations);
    final seasonIds = seasons.map((e) => asInt(e['id'])).toSet();
    final related = relations
        .where((edge) => edge['relationType'] != 'CHARACTER')
        .where((edge) => !seasonIds.contains(asInt(asMap(edge['node'])['id'])))
        .toList();
    final recommendations = asMapList(asMap(media['recommendations'])['nodes'])
        .map((node) => asMap(node['mediaRecommendation']))
        .where((node) => node.isNotEmpty)
        .toList();
    final links = asMapList(media['externalLinks'])
        .where(
          (link) =>
              link['type'] == 'STREAMING' && nonEmpty(link['url']) != null,
        )
        .toList();
    final episodes = isManga
        ? const <Map<String, dynamic>>[]
        : asMapList(media['streamingEpisodes']);
    final characters = asMapList(asMap(media['characters'])['edges']);

    return ListView(
      padding: EdgeInsets.only(
        bottom: MediaQuery.paddingOf(context).bottom + 32,
      ),
      children: [
        _Hero(media: media, entry: entry, isManga: isManga),
        _TitleBlock(media: media, isManga: isManga),
        const SizedBox(height: 18),
        _ActionBar(
          media: media,
          entry: entry,
          isManga: isManga,
          isMutating: isMutating,
          actions: actions,
        ),
        if (description.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
            child: _ExpandableText(description),
          ),
        if (entry != null)
          _RatingRow(
            score: asInt(entry['score']) ?? 0,
            enabled: !isMutating,
            onRate: actions.onRate,
          ),
        if (genres.isNotEmpty) _GenreRow(genres: genres),
        if (links.isNotEmpty)
          _Section(
            title: isManga ? 'Where to Read' : 'Where to Watch',
            height: 60,
            itemCount: links.length,
            itemBuilder: (context, index) => _LinkCard(
              link: links[index],
              onTap: () => actions.onOpenUrl(links[index]['url'].toString()),
            ),
          ),
        if (seasons.length > 1)
          _Section(
            title: isManga ? 'Series' : 'Seasons',
            height: 206,
            itemCount: seasons.length,
            itemBuilder: (context, index) {
              final season = seasons[index];
              final isCurrent = asInt(season['id']) == asInt(media['id']);
              return _PosterTile(
                media: season,
                highlighted: isCurrent,
                caption: isCurrent ? 'Viewing' : _yearFormat(season),
              );
            },
          ),
        if (episodes.isNotEmpty)
          _EpisodesSection(
            episodes: episodes,
            progress: asInt(entry?['progress']) ?? 0,
            duration: asInt(media['duration']),
            onOpen: actions.onOpenUrl,
          ),
        if (characters.isNotEmpty)
          _Section(
            title:
                !isManga &&
                    characters.any(
                      (edge) => asMapList(edge['voiceActors']).isNotEmpty,
                    )
                ? 'Cast'
                : 'Characters',
            height: 176,
            itemCount: characters.length,
            itemBuilder: (context, index) =>
                _PersonTile(edge: characters[index], showVoiceActor: !isManga),
          ),
        if (related.isNotEmpty)
          _Section(
            title: 'Related',
            height: 206,
            itemCount: related.length,
            itemBuilder: (context, index) => _PosterTile(
              media: asMap(related[index]['node']),
              caption: titleCaseEnum(
                related[index]['relationType']?.toString() ?? '',
              ),
            ),
          ),
        if (recommendations.isNotEmpty)
          _Section(
            title: 'More Like This',
            height: 206,
            itemCount: recommendations.length,
            itemBuilder: (context, index) => _PosterTile(
              media: recommendations[index],
              caption: _yearFormat(recommendations[index]),
            ),
          ),
      ],
    );
  }

  List<Map<String, dynamic>> _seasonEntries(
    List<Map<String, dynamic>> relations,
  ) {
    final type = media['type'];
    final items = <Map<String, dynamic>>[
      media,
      for (final edge in relations)
        if ((edge['relationType'] == 'PREQUEL' ||
                edge['relationType'] == 'SEQUEL') &&
            asMap(edge['node'])['type'] == type)
          asMap(edge['node']),
    ];
    items.sort(
      (a, b) => (mediaYear(a) ?? 9999).compareTo(mediaYear(b) ?? 9999),
    );
    return items;
  }

  static String _yearFormat(Map<String, dynamic> media) => [
    mediaYear(media)?.toString(),
    formatLabel(media['format']?.toString()),
  ].whereType<String>().where((part) => part.isNotEmpty).join(' · ');
}

class _Hero extends StatelessWidget {
  const _Hero({
    required this.media,
    required this.entry,
    required this.isManga,
  });

  final Map<String, dynamic> media;
  final Map<String, dynamic>? entry;
  final bool isManga;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final cover = asMap(media['coverImage']);
    final poster = nonEmpty(cover['extraLarge']) ?? nonEmpty(cover['large']);
    final backdrop = nonEmpty(media['bannerImage']) ?? poster;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final posterWidth = (screenWidth * 0.56).clamp(160.0, 240.0);
    final posterHeight = posterWidth * 1.45;
    final topInset = MediaQuery.paddingOf(context).top;
    final dpr = MediaQuery.devicePixelRatioOf(context);

    return SizedBox(
      height: topInset + 56 + posterHeight + 20,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (backdrop != null)
            Opacity(
              opacity: 0.45,
              child: ImageFiltered(
                imageFilter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
                child: Image.network(
                  backdrop,
                  fit: BoxFit.cover,
                  cacheWidth: (screenWidth * dpr / 3).round(),
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: const [0, 0.55, 1],
                colors: [
                  colors.background.withValues(alpha: 0.35),
                  colors.background.withValues(alpha: 0.75),
                  colors.background,
                ],
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 6,
            child: Column(
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.bottomCenter,
                  children: [
                    Container(
                      width: posterWidth,
                      height: posterHeight,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.45),
                            blurRadius: 28,
                            offset: const Offset(0, 14),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: _NetworkImage(url: poster, width: posterWidth),
                      ),
                    ),
                    if (entry != null)
                      Positioned(
                        bottom: -14,
                        child: _StatusPill(
                          status: entry!['status']?.toString(),
                          isManga: isManga,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status, required this.isManga});

  final String? status;
  final bool isManga;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: colors.divider),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            statusIcon(status, isManga: isManga),
            size: 14,
            color: colors.accent,
          ),
          const SizedBox(width: 6),
          Text(
            listStatusLabel(status, isManga: isManga).toUpperCase(),
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w700,
              letterSpacing: 1,
            ),
          ),
        ],
      ),
    );
  }
}

IconData statusIcon(String? status, {required bool isManga}) {
  switch (status) {
    case 'CURRENT':
      return isManga ? Icons.auto_stories_rounded : Icons.play_arrow_rounded;
    case 'COMPLETED':
      return Icons.check_rounded;
    case 'PAUSED':
      return Icons.pause_rounded;
    case 'DROPPED':
      return Icons.close_rounded;
    case 'PLANNING':
      return Icons.bookmark_rounded;
    case 'REPEATING':
      return Icons.replay_rounded;
    default:
      return Icons.add_rounded;
  }
}

class _TitleBlock extends StatelessWidget {
  const _TitleBlock({required this.media, required this.isManga});

  final Map<String, dynamic> media;
  final bool isManga;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final creator = _creator();
    final count = isManga ? asInt(media['chapters']) : asInt(media['episodes']);
    final duration = asInt(media['duration']);
    final volumes = asInt(media['volumes']);
    final meta = <String>[
      if (mediaYear(media) != null) '${mediaYear(media)}',
      if (count != null) isManga ? '$count ch.' : '$count eps.',
      if (!isManga && duration != null) '${duration}m',
      if (isManga && volumes != null) '$volumes vol.',
      formatLabel(media['format']?.toString()),
    ].where((part) => part.isNotEmpty).join('  ·  ');

    final status = media['status']?.toString();
    final nextAiring = asMap(media['nextAiringEpisode']);
    final nextEpisode = asInt(nextAiring['episode']);
    final airingAt = asInt(nextAiring['airingAt']);
    final statusLine = [
      mediaStatusLabel(status),
      if (nextEpisode != null && airingAt != null)
        'Ep $nextEpisode in ${timeUntil(airingAt)}',
    ].where((part) => part.isNotEmpty).join('  ·  ');

    final averageScore = asInt(media['averageScore']);
    final meanScore = asInt(media['meanScore']);
    final favourites = asInt(media['favourites']);
    final popularity = asInt(media['popularity']);

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 26, 20, 0),
      child: Column(
        children: [
          Text(
            mediaTitle(media),
            textAlign: TextAlign.center,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
              letterSpacing: -0.4,
              height: 1.15,
            ),
          ),
          if (creator != null) ...[
            const SizedBox(height: 6),
            Text.rich(
              TextSpan(
                text: '${creator.$1} ',
                children: [
                  TextSpan(
                    text: creator.$2,
                    style: TextStyle(
                      color: textTheme.bodyMedium?.color,
                      decoration: TextDecoration.underline,
                      decorationColor: colors.textMuted,
                    ),
                  ),
                ],
              ),
              textAlign: TextAlign.center,
              style: textTheme.bodySmall?.copyWith(color: colors.textMuted),
            ),
          ],
          if (meta.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              meta,
              textAlign: TextAlign.center,
              style: textTheme.bodySmall?.copyWith(color: colors.textMuted),
            ),
          ],
          if (statusLine.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              statusLine,
              textAlign: TextAlign.center,
              style: textTheme.labelMedium?.copyWith(
                color: status == 'RELEASING' ? colors.accent : colors.textMuted,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 16,
            runSpacing: 8,
            children: [
              if (averageScore != null)
                _Stat(
                  icon: Icons.star_rounded,
                  iconColor: const Color(0xFFFFC94D),
                  label: '$averageScore%',
                  tooltip: 'Average score',
                ),
              if (meanScore != null)
                _Stat(
                  icon: Icons.insights_rounded,
                  label: '$meanScore%',
                  tooltip: 'Mean score',
                ),
              if (favourites != null)
                _Stat(
                  icon: Icons.favorite_rounded,
                  iconColor: const Color(0xFFFF5C7A),
                  label: compactCount(favourites),
                  tooltip: 'Favourites',
                ),
              if (popularity != null)
                _Stat(
                  icon: Icons.people_alt_rounded,
                  label: compactCount(popularity),
                  tooltip: 'Users with this on their list',
                ),
            ],
          ),
        ],
      ),
    );
  }

  (String, String)? _creator() {
    final staff = asMapList(asMap(media['staff'])['edges']);
    final creatorPattern = RegExp(
      r'original creator|original story|story & art|^story',
      caseSensitive: false,
    );
    for (final edge in staff) {
      if (creatorPattern.hasMatch(edge['role']?.toString() ?? '')) {
        final name = nonEmpty(asMap(asMap(edge['node'])['name'])['full']);
        if (name != null) return ('Created by', name);
      }
    }
    final studios = asMapList(asMap(media['studios'])['nodes']);
    final studio = studios.isEmpty ? null : nonEmpty(studios.first['name']);
    return studio == null ? null : ('Animated by', studio);
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.icon,
    required this.label,
    required this.tooltip,
    this.iconColor,
  });

  final IconData icon;
  final String label;
  final String tooltip;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Tooltip(
      message: tooltip,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: iconColor ?? colors.iconMuted),
          const SizedBox(width: 4),
          Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

class _ActionBar extends StatelessWidget {
  const _ActionBar({
    required this.media,
    required this.entry,
    required this.isManga,
    required this.isMutating,
    required this.actions,
  });

  final Map<String, dynamic> media;
  final Map<String, dynamic>? entry;
  final bool isManga;
  final bool isMutating;
  final MediaDetailActions actions;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final status = entry?['status']?.toString();
    final progress = asInt(entry?['progress']) ?? 0;
    final total = isManga ? asInt(media['chapters']) : asInt(media['episodes']);
    final canDecrement = entry != null && !isMutating && progress > 0;
    final canIncrement =
        entry != null &&
        !isMutating &&
        (total == null || total <= 0 || progress < total);

    return Column(
      children: [
        SizedBox(
          height: 46,
          child: FilledButton.icon(
            onPressed: isMutating ? null : actions.onTrack,
            style: FilledButton.styleFrom(
              backgroundColor: colors.accent,
              foregroundColor: colors.actionText,
              disabledBackgroundColor: colors.accent.withValues(alpha: 0.6),
              padding: const EdgeInsets.symmetric(horizontal: 28),
              shape: const StadiumBorder(),
            ),
            icon: isMutating
                ? SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: colors.actionText,
                    ),
                  )
                : Icon(statusIcon(status, isManga: isManga)),
            label: Text(
              listStatusLabel(status, isManga: isManga).toUpperCase(),
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
              ),
            ),
          ),
        ),
        if (entry != null) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            height: 36,
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: colors.divider),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: isManga ? 'Previous chapter' : 'Previous episode',
                  visualDensity: VisualDensity.compact,
                  iconSize: 18,
                  onPressed: canDecrement
                      ? () => actions.onSetProgress(progress - 1)
                      : null,
                  icon: Icon(
                    Icons.remove_circle_outline_rounded,
                    color: canDecrement ? colors.iconMuted : null,
                  ),
                ),
                InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: isMutating ? null : actions.onEditProgress,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 4,
                    ),
                    child: Text(
                      '$progress/${(total != null && total > 0) ? total : '?'} '
                      '${isManga ? 'chapters' : 'episodes'}',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: isManga
                      ? 'Read next chapter'
                      : 'Watched next episode',
                  visualDensity: VisualDensity.compact,
                  iconSize: 18,
                  onPressed: canIncrement
                      ? () => actions.onSetProgress(progress + 1)
                      : null,
                  icon: Icon(Icons.add_circle_rounded, color: colors.accent),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _ExpandableText extends StatefulWidget {
  const _ExpandableText(this.text);

  final String text;

  @override
  State<_ExpandableText> createState() => _ExpandableTextState();
}

class _ExpandableTextState extends State<_ExpandableText> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final style = Theme.of(
      context,
    ).textTheme.bodyMedium?.copyWith(color: colors.textMuted, height: 1.5);
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: widget.text, style: style),
          maxLines: 4,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout(maxWidth: constraints.maxWidth);
        final overflows = painter.didExceedMaxLines;

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: overflows
              ? () => setState(() => _expanded = !_expanded)
              : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnimatedSize(
                duration: const Duration(milliseconds: 200),
                alignment: Alignment.topCenter,
                child: Text(
                  widget.text,
                  style: style,
                  maxLines: _expanded ? null : 4,
                  overflow: _expanded ? null : TextOverflow.ellipsis,
                ),
              ),
              if (overflows) ...[
                const SizedBox(height: 4),
                Text(
                  _expanded ? 'Show less' : 'Read more',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: colors.accent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _RatingRow extends StatelessWidget {
  const _RatingRow({
    required this.score,
    required this.enabled,
    required this.onRate,
  });

  final int score;
  final bool enabled;
  final ValueChanged<int> onRate;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final stars = (score / 20).round();
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 1; i <= 5; i++)
            IconButton(
              tooltip: '$i star${i == 1 ? '' : 's'}',
              visualDensity: VisualDensity.compact,
              onPressed: enabled ? () => onRate(i == stars ? 0 : i * 20) : null,
              icon: Icon(
                i <= stars ? Icons.star_rounded : Icons.star_outline_rounded,
                color: i <= stars ? const Color(0xFFFFC94D) : colors.iconMuted,
              ),
            ),
        ],
      ),
    );
  }
}

class _GenreRow extends StatelessWidget {
  const _GenreRow({required this.genres});

  final List<String> genres;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final genre in genres)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: colors.divider),
              ),
              child: Text(
                genre,
                style: Theme.of(
                  context,
                ).textTheme.labelSmall?.copyWith(color: colors.textMuted),
              ),
            ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.height,
    required this.itemCount,
    required this.itemBuilder,
  });

  final String title;
  final double height;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionHeader(title: title),
        SizedBox(
          height: height,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            scrollDirection: Axis.horizontal,
            itemCount: itemCount,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: itemBuilder,
          ),
        ),
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 26, 16, 10),
        child: Text(
          title,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
          ),
        ),
      ),
    );
  }
}

class _LinkCard extends StatelessWidget {
  const _LinkCard({required this.link, required this.onTap});

  final Map<String, dynamic> link;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final brand = _parseHex(link['color']?.toString()) ?? colors.accent;
    final language = nonEmpty(link['language']);
    return Material(
      color: colors.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          width: 156,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: colors.divider),
          ),
          child: Row(
            children: [
              Container(
                width: 8,
                height: 28,
                decoration: BoxDecoration(
                  color: brand,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      link['site']?.toString() ?? 'Link',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (language != null)
                      Text(
                        language,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: colors.textMuted,
                        ),
                      ),
                  ],
                ),
              ),
              Icon(Icons.north_east_rounded, size: 14, color: colors.iconMuted),
            ],
          ),
        ),
      ),
    );
  }

  static Color? _parseHex(String? hex) {
    if (hex == null || !hex.startsWith('#') || hex.length != 7) return null;
    final value = int.tryParse(hex.substring(1), radix: 16);
    return value == null ? null : Color(0xFF000000 | value);
  }
}

typedef _ParsedEpisode = ({
  Map<String, dynamic> data,
  int number,
  String title,
});

class _EpisodesSection extends StatefulWidget {
  const _EpisodesSection({
    required this.episodes,
    required this.progress,
    required this.duration,
    required this.onOpen,
  });

  final List<Map<String, dynamic>> episodes;
  final int progress;
  final int? duration;
  final ValueChanged<String> onOpen;

  @override
  State<_EpisodesSection> createState() => _EpisodesSectionState();
}

class _EpisodesSectionState extends State<_EpisodesSection> {
  static const double _itemExtent = 232;

  late final ScrollController _controller;

  List<_ParsedEpisode> get _parsed {
    final items = <_ParsedEpisode>[];
    for (var i = 0; i < widget.episodes.length; i++) {
      final episode = widget.episodes[i];
      final (number, title) = parseEpisodeTitle(
        episode['title']?.toString() ?? '',
      );
      items.add((data: episode, number: number ?? i + 1, title: title));
    }
    return items..sort((a, b) => a.number.compareTo(b.number));
  }

  @override
  void initState() {
    super.initState();
    final nextIndex = _parsed.indexWhere(
      (item) => item.number == widget.progress + 1,
    );
    _controller = ScrollController(
      initialScrollOffset: nextIndex > 0 ? (nextIndex - 0.3) * _itemExtent : 0,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final parsed = _parsed;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SectionHeader(title: 'Episodes'),
        SizedBox(
          height: 178,
          child: ListView.separated(
            controller: _controller,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            scrollDirection: Axis.horizontal,
            itemCount: parsed.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final episode = parsed[index];
              final url = nonEmpty(episode.data['url']);
              return _EpisodeCard(
                thumbnail: nonEmpty(episode.data['thumbnail']),
                title: episode.title,
                number: episode.number,
                duration: widget.duration,
                watched: episode.number <= widget.progress,
                isNext: episode.number == widget.progress + 1,
                onTap: url == null ? null : () => widget.onOpen(url),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _EpisodeCard extends StatelessWidget {
  const _EpisodeCard({
    required this.thumbnail,
    required this.title,
    required this.number,
    required this.duration,
    required this.watched,
    required this.isNext,
    required this.onTap,
  });

  final String? thumbnail;
  final String title;
  final int number;
  final int? duration;
  final bool watched;
  final bool isNext;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    const width = 220.0;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: SizedBox(
        width: width,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Opacity(
                      opacity: watched ? 0.55 : 1,
                      child: _NetworkImage(url: thumbnail, width: width),
                    ),
                    if (isNext)
                      DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: colors.accent, width: 2),
                        ),
                      ),
                    if (duration != null)
                      Positioned(
                        left: 8,
                        bottom: 8,
                        child: _Badge(label: '${duration}m'),
                      ),
                    if (watched)
                      Positioned(
                        right: 8,
                        top: 8,
                        child: _CheckBadge(color: colors.accent),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w600,
                color: isNext ? colors.accent : null,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              isNext ? 'E$number  ·  Up next' : 'E$number',
              style: textTheme.labelSmall?.copyWith(color: colors.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}

class _PersonTile extends StatelessWidget {
  const _PersonTile({required this.edge, required this.showVoiceActor});

  final Map<String, dynamic> edge;
  final bool showVoiceActor;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final character = asMap(edge['node']);
    final characterName =
        nonEmpty(asMap(character['name'])['full']) ?? 'Unknown';
    final actors = showVoiceActor
        ? asMapList(edge['voiceActors'])
        : const <Map<String, dynamic>>[];
    final actor = actors.isEmpty ? null : actors.first;
    final primaryName = actor == null
        ? characterName
        : nonEmpty(asMap(actor['name'])['full']) ?? characterName;
    final subtitle = actor == null
        ? titleCaseEnum(edge['role']?.toString() ?? '')
        : characterName;
    final image =
        nonEmpty(asMap(actor?['image'])['medium']) ??
        nonEmpty(asMap(character['image'])['medium']);
    const width = 96.0;

    return SizedBox(
      width: width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              width: width,
              height: 120,
              child: image == null
                  ? ColoredBox(
                      color: colors.surface,
                      child: Center(
                        child: Text(
                          _initials(primaryName),
                          style: textTheme.titleLarge?.copyWith(
                            color: colors.textMuted,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    )
                  : _NetworkImage(url: image, width: width),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            primaryName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.labelSmall?.copyWith(color: colors.textMuted),
          ),
        ],
      ),
    );
  }

  static String _initials(String name) => name
      .split(RegExp(r'\s+'))
      .where((part) => part.isNotEmpty)
      .take(2)
      .map((part) => part[0].toUpperCase())
      .join();
}

class _PosterTile extends StatelessWidget {
  const _PosterTile({
    required this.media,
    required this.caption,
    this.highlighted = false,
  });

  final Map<String, dynamic> media;
  final String caption;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final id = asInt(media['id']);
    final basePath = switch (media['type']) {
      'ANIME' => Routes.animeDetail,
      'MANGA' => Routes.mangaDetail,
      _ => null,
    };
    final inList = media['mediaListEntry'] != null;
    final score = asInt(media['averageScore']);
    const width = 112.0;

    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: (highlighted || id == null || basePath == null)
          ? null
          : () => context.push('$basePath/$id'),
      child: SizedBox(
        width: width,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 158,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: Container(
                      foregroundDecoration: highlighted
                          ? BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: colors.accent,
                                width: 2,
                              ),
                            )
                          : null,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: _NetworkImage(
                          url: nonEmpty(asMap(media['coverImage'])['large']),
                          width: width,
                        ),
                      ),
                    ),
                  ),
                  if (score != null)
                    Positioned(
                      left: 6,
                      top: 6,
                      child: _Badge(label: '$score%'),
                    ),
                  if (inList)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 6,
                      child: Center(child: _CheckBadge(color: colors.accent)),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              mediaTitle(media),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: highlighted ? colors.accent : null,
              ),
            ),
            if (caption.isNotEmpty)
              Text(
                caption,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.labelSmall?.copyWith(color: colors.textMuted),
              ),
          ],
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: Colors.white,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _CheckBadge extends StatelessWidget {
  const _CheckBadge({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.black.withValues(alpha: 0.35)),
      ),
      child: Icon(
        Icons.check_rounded,
        size: 13,
        color: AppColors.of(context).actionText,
      ),
    );
  }
}

class _NetworkImage extends StatelessWidget {
  const _NetworkImage({required this.url, required this.width});

  final String? url;
  final double width;

  @override
  Widget build(BuildContext context) {
    final placeholder = ColoredBox(color: AppColors.of(context).surface);
    if (url == null) return placeholder;
    return Image.network(
      url!,
      fit: BoxFit.cover,
      cacheWidth: (width * MediaQuery.devicePixelRatioOf(context)).round(),
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => placeholder,
    );
  }
}
