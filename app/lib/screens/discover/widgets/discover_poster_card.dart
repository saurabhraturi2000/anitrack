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
    final meta = media.compactPopularity.isNotEmpty
        ? media.compactPopularity
        : (media.averageScore != null ? '${media.averageScore}%' : '');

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
                clipBehavior: Clip.none,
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
                    top: 6,
                    right: 6,
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.45),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.more_horiz,
                        size: 18,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: -10,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          color: colors.surfaceAlt,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: colors.background,
                            width: 2,
                          ),
                        ),
                        child: Icon(
                          Icons.check_rounded,
                          size: 14,
                          color: colors.accent,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Icon(_formatIcon, size: 14, color: colors.iconMuted),
                if (meta.isNotEmpty) ...[
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      meta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: colors.textMuted,
                      ),
                    ),
                  ),
                ],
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
      height: 228,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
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
