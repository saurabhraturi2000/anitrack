import 'dart:async';

import 'package:anitrack/utils/api_service.dart';
import 'package:anitrack/utils/app_colors.dart';
import 'package:anitrack/utils/appearance_theme.dart';
import 'package:anitrack/utils/graphql.dart';
import 'package:anitrack/utils/routes.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

enum _MediaChip { all, anime, manga, movie }

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key, this.initialCategory, this.scope});

  final String? initialCategory;
  final String? scope;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;
  Timer? _debounce;

  bool _loading = false;
  bool _showingTop = true;
  String? _error;
  List<Map<String, dynamic>> _results = const [];
  late _SearchFilters _filters;
  _MediaChip _chip = _MediaChip.all;
  int _searchRequestId = 0;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
    _focusNode = FocusNode();
    _filters = _SearchFilters(
      genre: widget.initialCategory,
      type: _scopeToType(widget.scope),
      sort: 'SEARCH_MATCH',
      isAdult: false,
    );
    _chip = _chipFromType(_filters.type);
    _loadTopSearches();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Expanded(child: _buildResults(colors)),
            _SearchDock(
              colors: colors,
              controller: _controller,
              focusNode: _focusNode,
              selectedChip: _chip,
              activeFilterCount: _filters.activeCount,
              onChipSelected: _onChipSelected,
              onChanged: (_) => _scheduleSearch(),
              onSubmitted: (_) => _runSearch(),
              onClear: () {
                _controller.clear();
                _loadTopSearches();
              },
              onOpenFilters: _openFilterDrawer,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildResults(AppPalette colors) {
    if (_loading && _results.isEmpty) {
      return Center(child: CircularProgressIndicator(color: colors.accent));
    }

    if (_error != null && _results.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: TextStyle(color: colors.textMuted),
              ),
              const SizedBox(height: 12),
              TextButton(
                onPressed: _showingTop ? _loadTopSearches : _runSearch,
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    final title = _showingTop ? 'Top Searches' : 'Results';

    if (_results.isEmpty) {
      return Center(
        child: Text(
          'No results found.',
          style: TextStyle(color: colors.textMuted),
        ),
      );
    }

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.4,
              ),
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
          sliver: SliverGrid(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              mainAxisSpacing: 14,
              crossAxisSpacing: 10,
              childAspectRatio: 0.55,
            ),
            delegate: SliverChildBuilderDelegate((context, index) {
              final item = _results[index];
              return _SearchPosterTile(item: item, colors: colors);
            }, childCount: _results.length),
          ),
        ),
      ],
    );
  }

  void _onChipSelected(_MediaChip chip) {
    setState(() {
      _chip = chip;
      switch (chip) {
        case _MediaChip.all:
          _filters.type = null;
          _filters.format = null;
        case _MediaChip.anime:
          _filters.type = 'ANIME';
          _filters.format = null;
        case _MediaChip.manga:
          _filters.type = 'MANGA';
          _filters.format = null;
        case _MediaChip.movie:
          _filters.type = 'ANIME';
          _filters.format = 'MOVIE';
      }
    });
    if (_controller.text.trim().isEmpty && _filters.genre == null) {
      _loadTopSearches();
    } else {
      _runSearch();
    }
  }

  void _scheduleSearch() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      final term = _controller.text.trim();
      if (term.isEmpty && _filters.genre == null) {
        _loadTopSearches();
      } else {
        _runSearch();
      }
    });
  }

  Future<void> _loadTopSearches() async {
    final requestId = ++_searchRequestId;
    setState(() {
      _loading = true;
      _error = null;
      _showingTop = true;
    });

    try {
      final data = await ApiService.instance.request(
        GqlQuery.searchMedia,
        {
          'search': null,
          'type': _filters.type,
          'genre': _filters.genre,
          'format': _filters.format,
          'sort': ['TRENDING_DESC'],
          'isAdult': false,
          'page': 1,
          'perPage': 24,
        },
        const Duration(minutes: 2),
      );

      final page = data['Page'] as Map<String, dynamic>?;
      final list = (page?['media'] as List<dynamic>? ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList(growable: false);

      if (!mounted || requestId != _searchRequestId) return;
      setState(() {
        _results = list;
      });
    } catch (e) {
      if (!mounted || requestId != _searchRequestId) return;
      setState(() {
        _error = e.toString();
        _results = const [];
      });
    } finally {
      if (mounted && requestId == _searchRequestId) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _runSearch() async {
    final term = _controller.text.trim();
    if (term.isEmpty && _filters.activeCount == 0) {
      await _loadTopSearches();
      return;
    }

    final requestId = ++_searchRequestId;
    setState(() {
      _loading = true;
      _error = null;
      _showingTop = false;
    });

    try {
      Map<String, dynamic> data;
      try {
        data = await ApiService.instance.request(
          GqlQuery.searchMedia,
          _filters.toVariables(search: term),
          const Duration(minutes: 2),
        );
      } catch (e) {
        final message = e.toString();
        final isServerError = message.contains('Internal Server Error');
        if (!isServerError) rethrow;

        data = await ApiService.instance.request(
          GqlQuery.searchMedia,
          _filters.toSafeVariables(search: term),
          const Duration(minutes: 2),
        );
      }

      final page = data['Page'] as Map<String, dynamic>?;
      final list = (page?['media'] as List<dynamic>? ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList(growable: false);

      if (!mounted || requestId != _searchRequestId) return;
      setState(() {
        _results = list;
      });
    } catch (e) {
      if (!mounted || requestId != _searchRequestId) return;
      setState(() {
        _error = e.toString();
        _results = const [];
      });
    } finally {
      if (mounted && requestId == _searchRequestId) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _openFilterDrawer() async {
    final draft = _filters.copy();
    final yearController = TextEditingController(
      text: draft.seasonYear?.toString() ?? '',
    );
    final minScoreController = TextEditingController(
      text: draft.averageScoreGreater?.toString() ?? '',
    );
    final minProgressController = TextEditingController(
      text: draft.progressGreater?.toString() ?? '',
    );

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (bottomSheetContext) {
        final colors = AppColors.of(bottomSheetContext);
        return StatefulBuilder(
          builder: (context, setModalState) {
            return SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  16,
                  8,
                  16,
                  MediaQuery.of(context).viewInsets.bottom + 16,
                ),
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Filters',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 12),
                      _dropdown(
                        label: 'Type',
                        value: draft.type,
                        options: const ['ANIME', 'MANGA'],
                        onChanged: (v) => setModalState(() => draft.type = v),
                      ),
                      const SizedBox(height: 10),
                      _dropdown(
                        label: 'Genre',
                        value: draft.genre,
                        options: _genres,
                        onChanged: (v) => setModalState(() => draft.genre = v),
                      ),
                      const SizedBox(height: 10),
                      _dropdown(
                        label: 'Format',
                        value: draft.format,
                        options: const [
                          'TV',
                          'TV_SHORT',
                          'MOVIE',
                          'SPECIAL',
                          'OVA',
                          'ONA',
                          'MUSIC',
                          'MANGA',
                          'NOVEL',
                          'ONE_SHOT',
                        ],
                        onChanged: (v) => setModalState(() => draft.format = v),
                      ),
                      const SizedBox(height: 10),
                      _dropdown(
                        label: 'Status',
                        value: draft.status,
                        options: const [
                          'FINISHED',
                          'RELEASING',
                          'NOT_YET_RELEASED',
                          'CANCELLED',
                          'HIATUS',
                        ],
                        onChanged: (v) => setModalState(() => draft.status = v),
                      ),
                      const SizedBox(height: 10),
                      _dropdown(
                        label: 'Season',
                        value: draft.season,
                        options: const ['WINTER', 'SPRING', 'SUMMER', 'FALL'],
                        onChanged: (v) => setModalState(() => draft.season = v),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: yearController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Season Year',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 10),
                      _dropdown(
                        label: 'Country',
                        value: draft.countryOfOrigin,
                        options: const ['JP', 'KR', 'CN', 'TW', 'US'],
                        onChanged: (v) =>
                            setModalState(() => draft.countryOfOrigin = v),
                      ),
                      const SizedBox(height: 10),
                      _dropdown(
                        label: 'Sort',
                        value: draft.sort,
                        options: const [
                          'SEARCH_MATCH',
                          'POPULARITY_DESC',
                          'SCORE_DESC',
                          'TRENDING_DESC',
                          'START_DATE_DESC',
                          'ID_DESC',
                        ],
                        onChanged: (v) => setModalState(() => draft.sort = v),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: minScoreController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Min Score (0-100)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: minProgressController,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: draft.type == 'MANGA'
                              ? 'Min Chapters'
                              : 'Min Episodes',
                          border: const OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 10),
                      SwitchListTile(
                        value: draft.isAdult ?? false,
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Include Adult'),
                        onChanged: (v) =>
                            setModalState(() => draft.isAdult = v),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () {
                                setModalState(() {
                                  draft.reset();
                                  yearController.clear();
                                  minScoreController.clear();
                                  minProgressController.clear();
                                });
                              },
                              child: const Text('Clear'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: colors.accent,
                                foregroundColor: colors.actionText,
                              ),
                              onPressed: () {
                                draft.seasonYear = int.tryParse(
                                  yearController.text.trim(),
                                );
                                draft.averageScoreGreater = int.tryParse(
                                  minScoreController.text.trim(),
                                );
                                draft.progressGreater = int.tryParse(
                                  minProgressController.text.trim(),
                                );
                                setState(() {
                                  _filters = draft.copy();
                                  _chip = _chipFromType(_filters.type);
                                  if (_filters.format == 'MOVIE') {
                                    _chip = _MediaChip.movie;
                                  }
                                });
                                Navigator.of(bottomSheetContext).pop();
                                if (_controller.text.trim().isEmpty &&
                                    _filters.activeCount == 0) {
                                  _loadTopSearches();
                                } else {
                                  _runSearch();
                                }
                              },
                              child: const Text('Apply'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );

    yearController.dispose();
    minScoreController.dispose();
    minProgressController.dispose();
  }

  Widget _dropdown({
    required String label,
    required String? value,
    required List<String> options,
    required ValueChanged<String?> onChanged,
  }) {
    return DropdownButtonFormField<String>(
      initialValue: options.contains(value) ? value : null,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
      items: options
          .map((opt) => DropdownMenuItem<String>(value: opt, child: Text(opt)))
          .toList(),
      onChanged: onChanged,
    );
  }

  String? _scopeToType(String? scope) {
    if (scope == null) return null;
    switch (scope.toLowerCase()) {
      case 'anime':
        return 'ANIME';
      case 'manga':
        return 'MANGA';
      default:
        return null;
    }
  }

  _MediaChip _chipFromType(String? type) {
    switch (type) {
      case 'ANIME':
        return _MediaChip.anime;
      case 'MANGA':
        return _MediaChip.manga;
      default:
        return _MediaChip.all;
    }
  }
}

class _SearchDock extends StatelessWidget {
  const _SearchDock({
    required this.colors,
    required this.controller,
    required this.focusNode,
    required this.selectedChip,
    required this.activeFilterCount,
    required this.onChipSelected,
    required this.onChanged,
    required this.onSubmitted,
    required this.onClear,
    required this.onOpenFilters,
  });

  final AppPalette colors;
  final TextEditingController controller;
  final FocusNode focusNode;
  final _MediaChip selectedChip;
  final int activeFilterCount;
  final ValueChanged<_MediaChip> onChipSelected;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;
  final VoidCallback onClear;
  final VoidCallback onOpenFilters;

  @override
  Widget build(BuildContext context) {
    final chips = <(_MediaChip, String, IconData)>[
      (_MediaChip.all, 'Media', Icons.play_circle_outline_rounded),
      (_MediaChip.anime, 'Anime', Icons.tv_outlined),
      (_MediaChip.manga, 'Manga', Icons.menu_book_outlined),
      (_MediaChip.movie, 'Movies', Icons.movie_outlined),
    ];

    return Material(
      color: colors.surface,
      elevation: 8,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 38,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: chips.length + 1,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  if (index == chips.length) {
                    return GestureDetector(
                      onTap: onOpenFilters,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: BoxDecoration(
                          color: colors.surfaceAlt,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: colors.divider),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.tune_rounded,
                              size: 16,
                              color: colors.iconMuted,
                            ),
                            if (activeFilterCount > 0) ...[
                              const SizedBox(width: 6),
                              Text(
                                '$activeFilterCount',
                                style: TextStyle(
                                  color: colors.textMuted,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  }

                  final chip = chips[index];
                  final selected = chip.$1 == selectedChip;
                  return GestureDetector(
                    onTap: () => onChipSelected(chip.$1),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        color: selected ? colors.accent : colors.surfaceAlt,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: selected ? colors.accent : colors.divider,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            chip.$3,
                            size: 16,
                            color: selected
                                ? colors.actionText
                                : colors.iconMuted,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            chip.$2,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: selected
                                  ? colors.actionText
                                  : colors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
            Container(
              height: 48,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: colors.background,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: colors.divider),
              ),
              child: Row(
                children: [
                  Icon(Icons.search_rounded, color: colors.iconMuted, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: controller,
                      focusNode: focusNode,
                      style: TextStyle(color: colors.textMuted, fontSize: 15),
                      textInputAction: TextInputAction.search,
                      onChanged: onChanged,
                      onSubmitted: onSubmitted,
                      decoration: InputDecoration(
                        isDense: true,
                        border: InputBorder.none,
                        hintText: 'Search anime & manga...',
                        hintStyle: TextStyle(
                          color: colors.iconMuted,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ),
                  ListenableBuilder(
                    listenable: controller,
                    builder: (context, _) {
                      if (controller.text.isEmpty) {
                        return const SizedBox.shrink();
                      }
                      return GestureDetector(
                        onTap: onClear,
                        child: Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: colors.iconMuted,
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SearchPosterTile extends StatelessWidget {
  const _SearchPosterTile({required this.item, required this.colors});

  final Map<String, dynamic> item;
  final AppPalette colors;

  @override
  Widget build(BuildContext context) {
    final id = (item['id'] as num?)?.toInt();
    final type = item['type']?.toString();
    final format = item['format']?.toString();
    final titleData = item['title'] as Map<String, dynamic>? ?? const {};
    final title = titleData['english']?.toString().trim().isNotEmpty == true
        ? titleData['english'].toString()
        : (titleData['romaji']?.toString() ?? 'Untitled');
    final cover = (item['coverImage'] as Map<String, dynamic>?)?['large'];
    final year = (item['startDate'] as Map<String, dynamic>?)?['year'];
    final episodes = item['episodes'];
    final chapters = item['chapters'];
    final duration = item['duration'];

    final metaParts = <String>[];
    if (year != null) metaParts.add('$year');
    if (type == 'MANGA') {
      if (chapters != null) metaParts.add('$chapters ch.');
    } else if (format == 'MOVIE' && duration != null) {
      final hours = (duration as num).toInt() ~/ 60;
      final mins = (duration).toInt() % 60;
      metaParts.add(hours > 0 ? '${hours}h ${mins}m' : '${mins}m');
    } else if (episodes != null) {
      metaParts.add('$episodes eps.');
    }

    final icon = switch (format) {
      'MOVIE' => Icons.movie_outlined,
      'MANGA' || 'NOVEL' || 'ONE_SHOT' => Icons.menu_book_outlined,
      _ => Icons.tv_outlined,
    };

    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: (id == null || type == null)
          ? null
          : () {
              final route = type == 'MANGA'
                  ? Routes.mangaDetail
                  : Routes.animeDetail;
              context.push('$route/$id');
            },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: cover == null
                        ? ColoredBox(color: colors.surface)
                        : Image.network(
                            cover.toString(),
                            fit: BoxFit.cover,
                            cacheWidth:
                                (140 * MediaQuery.devicePixelRatioOf(context))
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
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.45),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.more_horiz,
                      size: 16,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(icon, size: 13, color: colors.iconMuted),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  metaParts.join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: colors.textMuted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

class _SearchFilters {
  _SearchFilters({
    this.type,
    this.genre,
    this.format,
    this.status,
    this.season,
    this.seasonYear,
    this.countryOfOrigin,
    this.sort,
    this.averageScoreGreater,
    this.progressGreater,
    this.isAdult,
  });

  String? type;
  String? genre;
  String? format;
  String? status;
  String? season;
  int? seasonYear;
  String? countryOfOrigin;
  String? sort;
  int? averageScoreGreater;
  int? progressGreater;
  bool? isAdult;

  int get activeCount {
    final fields = [
      type,
      genre,
      format,
      status,
      season,
      seasonYear,
      countryOfOrigin,
      sort != null && sort != 'SEARCH_MATCH' ? sort : null,
      averageScoreGreater,
      progressGreater,
      isAdult == true ? true : null,
    ];
    return fields.where((e) => e != null).length;
  }

  _SearchFilters copy() => _SearchFilters(
    type: type,
    genre: genre,
    format: format,
    status: status,
    season: season,
    seasonYear: seasonYear,
    countryOfOrigin: countryOfOrigin,
    sort: sort,
    averageScoreGreater: averageScoreGreater,
    progressGreater: progressGreater,
    isAdult: isAdult,
  );

  void reset() {
    type = null;
    genre = null;
    format = null;
    status = null;
    season = null;
    seasonYear = null;
    countryOfOrigin = null;
    sort = 'SEARCH_MATCH';
    averageScoreGreater = null;
    progressGreater = null;
    isAdult = false;
  }

  Map<String, dynamic> toVariables({required String search}) {
    final effectiveSort = (sort == null || sort!.isEmpty)
        ? (search.isEmpty ? 'POPULARITY_DESC' : 'SEARCH_MATCH')
        : sort!;

    final shouldUseSearchMatch =
        effectiveSort == 'SEARCH_MATCH' && search.isNotEmpty;
    final normalizedSort = shouldUseSearchMatch
        ? 'SEARCH_MATCH'
        : effectiveSort;

    return {
      'search': search.isEmpty ? null : search,
      'type': type,
      'genre': genre,
      'format': format,
      'status': status,
      'season': season,
      'seasonYear': seasonYear,
      'countryOfOrigin': countryOfOrigin,
      'sort': [normalizedSort],
      'averageScoreGreater': averageScoreGreater,
      'episodesGreater': type == 'MANGA' ? null : progressGreater,
      'chaptersGreater': type == 'MANGA' ? progressGreater : null,
      'isAdult': isAdult ?? false,
      'page': 1,
      'perPage': 30,
    };
  }

  Map<String, dynamic> toSafeVariables({required String search}) {
    final hasSearch = search.isNotEmpty;
    return {
      'search': hasSearch ? search : null,
      'type': type,
      'genre': genre,
      'format': format,
      'sort': [hasSearch ? 'SEARCH_MATCH' : 'POPULARITY_DESC'],
      'isAdult': isAdult ?? false,
      'page': 1,
      'perPage': 30,
    };
  }
}

const List<String> _genres = [
  'Action',
  'Adventure',
  'Comedy',
  'Drama',
  'Ecchi',
  'Fantasy',
  'Horror',
  'Mahou Shoujo',
  'Mecha',
  'Music',
  'Mystery',
  'Psychological',
  'Romance',
  'Sci-Fi',
  'Slice of Life',
  'Sports',
  'Supernatural',
  'Thriller',
];
