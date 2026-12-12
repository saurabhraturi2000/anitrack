import 'package:anitrack/models/media_model.dart';
import 'package:anitrack/widgets/vertical_anime_card.dart';
import 'package:flutter/material.dart';

class UpcomingSection extends StatelessWidget {
  final MediaModel data;
  final String? detailRouteBasePath;
  const UpcomingSection({
    super.key,
    required this.data,
    this.detailRouteBasePath,
  });

  @override
  Widget build(BuildContext context) {
    final items = data.media;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 220),
      child: items == null
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: items.length,
              itemBuilder: (context, index) {
                return VerticalAnimeCard(
                  media: items[index],
                  detailRouteBasePath: detailRouteBasePath,
                );
              },
            ),
    );
  }
}

