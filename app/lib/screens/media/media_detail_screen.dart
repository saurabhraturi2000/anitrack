import 'package:anitrack/screens/home/provider/home_state_provider.dart';
import 'package:anitrack/screens/media/media_detail_data.dart';
import 'package:anitrack/screens/media/widgets/media_detail_body.dart';
import 'package:anitrack/utils/api_service.dart';
import 'package:anitrack/utils/app_colors.dart';
import 'package:anitrack/utils/graphql.dart';
import 'package:anitrack/utils/routes.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

final mediaDetailProvider = FutureProvider.family<Map<String, dynamic>, int>((
  ref,
  mediaId,
) async {
  final data = await ApiService.instance.request(GqlQuery.mediaDetails, {
    'id': mediaId,
  }, const Duration(minutes: 2));
  return asMap(data['Media']);
});

const _listStatuses = <String>[
  'CURRENT',
  'COMPLETED',
  'PAUSED',
  'DROPPED',
  'PLANNING',
  'REPEATING',
];

class MediaDetailScreen extends ConsumerStatefulWidget {
  const MediaDetailScreen({
    super.key,
    required this.mediaId,
    required this.isManga,
  });

  final int mediaId;
  final bool isManga;

  @override
  ConsumerState<MediaDetailScreen> createState() => _MediaDetailScreenState();
}

class _MediaDetailScreenState extends ConsumerState<MediaDetailScreen> {
  bool _isMutating = false;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final mediaAsync = ref.watch(mediaDetailProvider(widget.mediaId));

    return Scaffold(
      backgroundColor: colors.background,
      body: Stack(
        fit: StackFit.expand,
        children: [
          mediaAsync.when(
            data: (media) => MediaDetailBody(
              media: media,
              isManga: widget.isManga,
              isMutating: _isMutating,
              actions: MediaDetailActions(
                onTrack: () => _openTrackSheet(media),
                onSetProgress: (next) => _setProgress(media, next),
                onEditProgress: () => _openProgressDialog(media),
                onRate: (score) => _save(media, scoreRaw: score),
                onOpenUrl: _openUrl,
              ),
            ),
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) => Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(error.toString(), textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: () =>
                          ref.invalidate(mediaDetailProvider(widget.mediaId)),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Align(
            alignment: Alignment.topLeft,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: IconButton.filled(
                  tooltip: 'Back',
                  style: IconButton.styleFrom(
                    backgroundColor: colors.background.withValues(alpha: 0.6),
                    foregroundColor: Theme.of(context).colorScheme.onSurface,
                  ),
                  onPressed: () => context.canPop()
                      ? context.pop()
                      : context.go(Routes.home),
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  int? _total(Map<String, dynamic> media) {
    final total = widget.isManga
        ? asInt(media['chapters'])
        : asInt(media['episodes']);
    return (total != null && total > 0) ? total : null;
  }

  Future<void> _setProgress(Map<String, dynamic> media, int value) {
    final entry = asMap(media['mediaListEntry']);
    final total = _total(media);
    final next = total != null ? value.clamp(0, total) : value.clamp(0, 99999);
    final status = entry['status']?.toString();
    final nextStatus = total != null && next >= total
        ? 'COMPLETED'
        : (status == null ||
              status == 'PLANNING' ||
              (status == 'COMPLETED' && total != null && next < total))
        ? 'CURRENT'
        : null;
    return _save(media, progress: next, status: nextStatus);
  }

  Future<void> _openProgressDialog(Map<String, dynamic> media) async {
    final entry = asMap(media['mediaListEntry']);
    final current = asInt(entry['progress']) ?? 0;
    final total = _total(media);
    final unit = widget.isManga ? 'chapters' : 'episodes';
    final controller = TextEditingController(text: '$current')
      ..selection = TextSelection(
        baseOffset: 0,
        extentOffset: '$current'.length,
      );

    final result = await showDialog<int>(
      context: context,
      builder: (dialogContext) {
        void submit() {
          final parsed = int.tryParse(controller.text.trim());
          Navigator.of(dialogContext).pop(parsed);
        }

        return AlertDialog(
          title: Text(widget.isManga ? 'Chapters read' : 'Episodes watched'),
          content: TextField(
            controller: controller,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              suffixText: total == null ? unit : '/ $total $unit',
            ),
            onSubmitted: (_) => submit(),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(onPressed: submit, child: const Text('Set')),
          ],
        );
      },
    );
    controller.dispose();

    if (result != null && result != current) {
      await _setProgress(media, result);
    }
  }

  Future<void> _save(
    Map<String, dynamic> media, {
    String? status,
    int? progress,
    int? scoreRaw,
  }) async {
    final mediaId = asInt(media['id']);
    if (mediaId == null) return;
    await _mutate(GqlQuery.saveMediaListEntry, {
      'mediaId': mediaId,
      'status': ?status,
      'progress': ?progress,
      'scoreRaw': ?scoreRaw,
    }, refreshLists: true);
  }

  Future<void> _toggleFavourite(Map<String, dynamic> media) async {
    final mediaId = asInt(media['id']);
    if (mediaId == null) return;
    await _mutate(GqlQuery.toggleFavourite, {
      widget.isManga ? 'mangaId' : 'animeId': mediaId,
    });
  }

  Future<void> _mutate(
    String mutation,
    Map<String, dynamic> variables, {
    bool refreshLists = false,
  }) async {
    setState(() => _isMutating = true);
    try {
      await ApiService.instance.request(mutation, variables);
      ApiService.instance.invalidateCacheContaining('MediaDetails');
      ref.invalidate(mediaDetailProvider(widget.mediaId));
      await ref.read(mediaDetailProvider(widget.mediaId).future);
      if (refreshLists) await _refreshLists();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      if (mounted) setState(() => _isMutating = false);
    }
  }

  Future<void> _refreshLists() async {
    if (widget.isManga) {
      await ref.read(currentMangaFeedProvider.notifier).refresh();
    } else {
      ApiService.instance.invalidateCacheContaining('MediaListCollection');
      ref.invalidate(currentAnimesProvider);
    }
  }

  Future<void> _openUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Could not open link')));
    }
  }

  Future<void> _openTrackSheet(Map<String, dynamic> media) async {
    final entry = media['mediaListEntry'] == null
        ? null
        : asMap(media['mediaListEntry']);
    final listEntryId = asInt(entry?['id']);
    final currentStatus = entry?['status']?.toString();
    final total = _total(media);
    final siteUrl = nonEmpty(media['siteUrl']);
    final isFavourite = media['isFavourite'] == true;
    final isManga = widget.isManga;

    final subtitle = entry == null
        ? 'Track'
        : '${listStatusLabel(currentStatus, isManga: isManga)}  ·  '
              '${asInt(entry['progress']) ?? 0}/${total ?? '?'} '
              '${isManga ? 'chapters' : 'episodes'}';

    final action = await showModalBottomSheet<VoidCallback>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: AppColors.of(context).surface,
      builder: (sheetContext) => TrackSheet(
        title: mediaTitle(media),
        subtitle: subtitle,
        options: [
          for (final status in _listStatuses)
            TrackOption(
              icon: _sheetStatusIcon(status),
              label: _sheetStatusLabel(status),
              selected: status == currentStatus,
              onSelected: () => _save(
                media,
                status: status,
                progress: status == 'COMPLETED' ? total : null,
              ),
            ),
        ],
        extraOptions: [
          TrackOption(
            icon: isFavourite
                ? Icons.favorite_rounded
                : Icons.favorite_border_rounded,
            label: isFavourite ? 'Remove from favourites' : 'Add to favourites',
            onSelected: () => _toggleFavourite(media),
          ),
          if (siteUrl != null)
            TrackOption(
              icon: Icons.open_in_new_rounded,
              label: 'Open on AniList',
              onSelected: () => _openUrl(siteUrl),
            ),
          if (listEntryId != null)
            TrackOption(
              icon: Icons.delete_outline_rounded,
              label: 'Remove from list',
              destructive: true,
              onSelected: () => _mutate(GqlQuery.deleteMediaListEntry, {
                'id': listEntryId,
              }, refreshLists: true),
            ),
        ],
      ),
    );
    action?.call();
  }

  IconData _sheetStatusIcon(String status) => switch (status) {
    'CURRENT' => Icons.visibility_outlined,
    'COMPLETED' => Icons.check_rounded,
    'PLANNING' => Icons.bookmark_border_rounded,
    'PAUSED' => Icons.pause_rounded,
    'DROPPED' => Icons.close_rounded,
    _ => Icons.replay_rounded,
  };

  String _sheetStatusLabel(String status) {
    final verb = widget.isManga ? 'reading' : 'watching';
    return switch (status) {
      'CURRENT' => 'Now $verb',
      'PLANNING' => 'Plan to ${widget.isManga ? 'read' : 'watch'}',
      'PAUSED' => 'On hold',
      _ => listStatusLabel(status, isManga: widget.isManga),
    };
  }
}

class TrackOption {
  const TrackOption({
    required this.icon,
    required this.label,
    required this.onSelected,
    this.selected = false,
    this.destructive = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onSelected;
  final bool selected;
  final bool destructive;
}

/// Pops with the chosen option's callback so the action runs after the sheet
/// has closed.
class TrackSheet extends StatelessWidget {
  const TrackSheet({
    super.key,
    required this.title,
    required this.subtitle,
    required this.options,
    this.extraOptions = const [],
  });

  final String title;
  final String subtitle;
  final List<TrackOption> options;
  final List<TrackOption> extraOptions;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: textTheme.bodySmall?.copyWith(
                        color: colors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              Divider(
                height: 1,
                indent: 24,
                endIndent: 24,
                color: colors.divider,
              ),
              const SizedBox(height: 6),
              for (final option in options) _OptionTile(option: option),
              if (extraOptions.isNotEmpty) ...[
                const SizedBox(height: 6),
                Divider(
                  height: 1,
                  indent: 24,
                  endIndent: 24,
                  color: colors.divider,
                ),
                const SizedBox(height: 6),
                for (final option in extraOptions) _OptionTile(option: option),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _OptionTile extends StatelessWidget {
  const _OptionTile({required this.option});

  final TrackOption option;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final color = option.destructive
        ? Theme.of(context).colorScheme.error
        : option.selected
        ? colors.accent
        : null;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 24),
      minLeadingWidth: 28,
      leading: Icon(option.icon, color: color),
      title: Text(
        option.label.toUpperCase(),
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
          color: color,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.6,
        ),
      ),
      trailing: option.selected
          ? Icon(Icons.check_circle_rounded, color: colors.accent, size: 20)
          : null,
      onTap: () => Navigator.of(context).pop(option.onSelected),
    );
  }
}
