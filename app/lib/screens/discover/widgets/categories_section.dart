import 'package:flutter/material.dart';
import 'package:anitrack/utils/app_colors.dart';

class CategoriesSection extends StatelessWidget {
  const CategoriesSection({
    super.key,
    this.onCategorySelected,
  });

  final ValueChanged<String>? onCategorySelected;

  static const List<(String, IconData)> _genres = [
    ('Action', Icons.sports_kabaddi),
    ('Adventure', Icons.explore),
    ('Comedy', Icons.emoji_emotions),
    ('Drama', Icons.theater_comedy),
    ('Ecchi', Icons.heart_broken),
    ('Fantasy', Icons.castle),
    ('Hentai', Icons.warning),
    ('Horror', Icons.masks),
    ('Mahou Shoujo', Icons.stars),
    ('Mecha', Icons.android),
    ('Music', Icons.music_note),
    ('Mystery', Icons.question_mark),
    ('Psychological', Icons.psychology),
    ('Romance', Icons.favorite),
    ('Sci-Fi', Icons.rocket),
    ('Slice of Life', Icons.home),
    ('Sports', Icons.fitness_center),
    ('Supernatural', Icons.bolt),
    ('Thriller', Icons.local_police),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        itemCount: _genres.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final (name, icon) = _genres[index];
          return InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => onCategorySelected?.call(name),
            child: Chip(
              backgroundColor: colors.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: BorderSide(color: colors.divider),
              ),
              avatar: Icon(icon, color: colors.accent, size: 18),
              label: Text(
                name,
                style: TextStyle(
                  color: colors.textMuted,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

