import 'package:anitrack/utils/app_colors.dart';
import 'package:flutter/material.dart';

class DiscoverSectionHeader extends StatelessWidget {
  const DiscoverSectionHeader({super.key, required this.title, this.onTap});

  final String title;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Text(
      title,
      style: Theme.of(context).textTheme.titleMedium?.copyWith(
        fontSize: 18,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.3,
      ),
    );
    return Semantics(
      header: true,
      button: onTap != null,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
        child: onTap == null
            ? text
            : InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: onTap,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    text,
                    const SizedBox(width: 4),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 22,
                      color: AppColors.of(context).iconMuted,
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}
