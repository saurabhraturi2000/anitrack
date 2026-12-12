import 'package:anitrack/models/media_model.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class VerticalAnimeCard extends StatelessWidget {
  const VerticalAnimeCard({
    super.key,
    required this.media,
    this.detailRouteBasePath,
  });

  final Media media;
  final String? detailRouteBasePath;

  @override
  Widget build(BuildContext context) {
    final coverUrl = media.coverImage?.large;
    final title = media.title?.english ?? media.title?.romaji ?? 'Untitled';

    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: (detailRouteBasePath != null && media.id != null)
          ? () => context.push('$detailRouteBasePath/${media.id}')
          : null,
      child: Column(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 140,
                  child: (coverUrl != null && coverUrl.isNotEmpty)
                      ? Image.network(
                          coverUrl,
                          fit: BoxFit.cover,
                          cacheWidth:
                              (140 * MediaQuery.devicePixelRatioOf(context))
                                  .round(),
                          gaplessPlayback: true,
                        )
                      : ColoredBox(
                          color: Theme.of(context).colorScheme.surfaceContainer,
                        ),
                ),
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.only(top: 8),
            width: 150,
            child: Text(
              title,
              style: const TextStyle(fontSize: 13),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
