import 'package:anitrack/screens/media/media_detail_screen.dart';
import 'package:flutter/material.dart';

class AnimeDetailScreen extends StatelessWidget {
  const AnimeDetailScreen({super.key, required this.mediaId});

  final int mediaId;

  @override
  Widget build(BuildContext context) =>
      MediaDetailScreen(mediaId: mediaId, isManga: false);
}
