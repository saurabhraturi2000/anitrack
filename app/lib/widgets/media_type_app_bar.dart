import 'package:anitrack/utils/app_colors.dart';
import 'package:flutter/material.dart';

enum MediaTab { anime, manga }

class MediaTypeAppBar extends StatelessWidget implements PreferredSizeWidget {
  const MediaTypeAppBar({
    super.key,
    required this.selected,
    required this.onChanged,
    this.actions,
  });

  final MediaTab selected;
  final ValueChanged<MediaTab> onChanged;
  final List<Widget>? actions;

  @override
  Size get preferredSize => const Size.fromHeight(60);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      automaticallyImplyLeading: false,
      centerTitle: false,
      scrolledUnderElevation: 0,
      toolbarHeight: preferredSize.height,
      titleSpacing: 0,
      title: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.only(left: 16),
        child: Row(
          children: [
            MediaChoiceChip(
              label: 'Anime',
              icon: Icons.play_circle_outline_rounded,
              selected: selected == MediaTab.anime,
              onTap: () => onChanged(MediaTab.anime),
            ),
            const SizedBox(width: 8),
            MediaChoiceChip(
              label: 'Manga',
              icon: Icons.menu_book_rounded,
              selected: selected == MediaTab.manga,
              onTap: () => onChanged(MediaTab.manga),
            ),
          ],
        ),
      ),
      actions: actions,
    );
  }
}

class MediaChoiceChip extends StatelessWidget {
  const MediaChoiceChip({
    super.key,
    required this.label,
    this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData? icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final foreground = selected ? colors.accent : colors.textMuted;
    return ChoiceChip(
      selected: selected,
      onSelected: (value) {
        if (value) onTap();
      },
      showCheckmark: false,
      avatar: icon == null ? null : Icon(icon, size: 17, color: foreground),
      labelPadding: EdgeInsets.symmetric(horizontal: icon == null ? 8 : 5),
      label: Text(label),
      labelStyle: TextStyle(
        color: foreground,
        fontSize: 13,
        fontWeight: FontWeight.w600,
      ),
      selectedColor: colors.accent.withValues(alpha: 0.15),
      backgroundColor: colors.surface,
      shape: const StadiumBorder(),
      side: BorderSide.none,
    );
  }
}
