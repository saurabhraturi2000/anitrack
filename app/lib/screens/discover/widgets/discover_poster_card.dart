import 'package:anitrack/models/media_model.dart';
import 'package:anitrack/utils/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class DiscoverPosterCard extends StatelessWidget {
  const DiscoverPosterCard({
    super.key,
    required this.media,
    this.detailRouteBasePath,
    this.width = 124,
  });

  final Media media;
  final String? detailRouteBasePath;
  final double width;

  IconData get _formatIcon {
    switch (media.format) {
      case 'MOVIE':
        return Icons.movie_outlined;
      case 'MANGA':
      case 'NOVEL':
      case 'ONE_SHOT':
        return Icons.menu_book_outlined;
      default:
        return Icons.tv_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final imageUrl = media.coverImage?.large;

    return InkWell(
      borderRadius: BorderRadius.circular(13),
      onTap: (detailRouteBasePath != null && media.id != null)
          ? () => context.push('$detailRouteBasePath/${media.id}')
          : null,
      child: SizedBox(
        width: width,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(13),
                child: imageUrl == null
                    ? ColoredBox(color: colors.surface)
                    : Image.network(
                        imageUrl,
                        fit: BoxFit.cover,
                        cacheWidth:
                            (width * MediaQuery.devicePixelRatioOf(context))
                                .round(),
                        gaplessPlayback: true,
                        errorBuilder: (_, _, _) =>
                            ColoredBox(color: colors.surface),
                      ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(_formatIcon, size: 14, color: colors.iconMuted),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    media.displayTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class DiscoverPosterSection extends StatelessWidget {
  const DiscoverPosterSection({
    super.key,
    required this.data,
    this.detailRouteBasePath,
  });

  final MediaModel data;
  final String? detailRouteBasePath;

  @override
  Widget build(BuildContext context) {
    final items = data.media ?? const <Media>[];
    if (items.isEmpty) {
      return const SizedBox(height: 200);
    }

    return SizedBox(
      height: 220,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        scrollDirection: Axis.horizontal,
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (context, index) {
          return DiscoverPosterCard(
            media: items[index],
            detailRouteBasePath: detailRouteBasePath,
          );
        },
      ),
    );
  }
}
