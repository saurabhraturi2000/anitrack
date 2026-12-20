import 'dart:async';

import 'package:anitrack/utils/api_service.dart';
import 'package:anitrack/utils/app_colors.dart';
import 'package:anitrack/utils/appearance_theme.dart';
import 'package:anitrack/utils/graphql.dart';
import 'package:anitrack/utils/routes.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

enum _MediaChip { anime, manga }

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
  _MediaChip _chip = _MediaChip.anime;
  int _searchRequestId = 0;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
    _focusNode = FocusNode();
    // Always land on Anime unless the route explicitly asks for manga.
    final initialType =
        _scopeToType(widget.scope) == 'MANGA' ? 'MANGA' : 'ANIME';
    _filters = _SearchFilters(
      genre: widget.initialCategory,
      type: initialType,
      sort: 'SEARCH_MATCH',
      isAdult: false,
    );
    _chip = initialType == 'MANGA' ? _MediaChip.manga : _MediaChip.anime;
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
              selectedChip: _chip == _MediaChip.manga
                  ? _MediaChip.manga
                  : _MediaChip.anime,
              activeFilterCount: _filters.extraFilterCount,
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
        case _MediaChip.anime:
          _filters.type = 'ANIME';
          _filters.format = null;
        case _MediaChip.manga:
          _filters.type = 'MANGA';
          _filters.format = null;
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
          'type': ?_filters.type,
          'genre': ?_filters.genre,
          'format': ?_filters.format,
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
    if (term.isEmpty && _filters.extraFilterCount == 0) {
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
    final applied = await showModalBottomSheet<_SearchFilters>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (bottomSheetContext) {
        return _SearchFiltersSheet(initial: _filters.copy());
      },
    );

    if (!mounted || applied == null) return;

    setState(() {
      _filters = applied;
      _filters.type ??= 'ANIME';
      if (_filters.type != 'ANIME' && _filters.type != 'MANGA') {
        _filters.type = 'ANIME';
      }
      _chip = _chipFromType(_filters.type);
    });

    if (_controller.text.trim().isEmpty && _filters.extraFilterCount == 0) {
      _loadTopSearches();
    } else {
      _runSearch();
    }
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
      case 'MANGA':
        return _MediaChip.manga;
      case 'ANIME':
      default:
        return _MediaChip.anime;
    }
  }
}

class _SearchFiltersSheet extends StatefulWidget {
  const _SearchFiltersSheet({required this.initial});

  final _SearchFilters initial;

  @override
  State<_SearchFiltersSheet> createState() => _SearchFiltersSheetState();
}

class _SearchFiltersSheetState extends State<_SearchFiltersSheet> {
  late final _SearchFilters _draft;

  static const _formats = [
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
  ];
  static const _statuses = [
    'FINISHED',
    'RELEASING',
    'NOT_YET_RELEASED',
    'CANCELLED',
    'HIATUS',
  ];
  static const _seasons = ['WINTER', 'SPRING', 'SUMMER', 'FALL'];
  static const _countries = ['JP', 'KR', 'CN', 'TW', 'US'];
  static const _sorts = [
    'SEARCH_MATCH',
    'POPULARITY_DESC',
    'SCORE_DESC',
    'TRENDING_DESC',
    'START_DATE_DESC',
    'ID_DESC',
  ];

  @override
  void initState() {
    super.initState();
    _draft = widget.initial.copy();
    _draft.type ??= 'ANIME';
  }

  Future<void> _pickOption({
    required String title,
    required String? current,
    required List<String> options,
    required ValueChanged<String?> onSelected,
  }) async {
    final result = await showModalBottomSheet<String?>(
      context: context,
      showDragHandle: true,
      backgroundColor: AppColors.of(context).surface,
      builder: (sheetContext) {
        final colors = AppColors.of(sheetContext);
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.65,
            ),
            child: ListView(
              shrinkWrap: true,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                  child: Text(
                    title,
                    style: Theme.of(sheetContext).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                ListTile(
                  title: const Text('Any'),
                  trailing: current == null
                      ? Icon(Icons.check_rounded, color: colors.accent)
                      : null,
                  onTap: () => Navigator.of(sheetContext).pop(''),
                ),
                for (final opt in options)
                  ListTile(
                    title: Text(_prettyOption(opt)),
                    trailing: current == opt
                        ? Icon(Icons.check_rounded, color: colors.accent)
                        : null,
                    onTap: () => Navigator.of(sheetContext).pop(opt),
                  ),
              ],
            ),
          ),
        );
      },
    );
    if (result == null || !mounted) return;
    setState(() => onSelected(result.isEmpty ? null : result));
  }

  static String _prettyOption(String raw) {
    if (raw.length <= 3) return raw;
    return raw
        .split('_')
        .where((p) => p.isNotEmpty)
        .map((p) => p[0] + p.substring(1).toLowerCase())
        .join(' ');
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final minScore = (_draft.averageScoreGreater ?? 0).clamp(0, 100);
    final currentYear = DateTime.now().year + 1;
    final years = [for (var y = currentYear; y >= 1980; y--) '$y'];

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          4,
          20,
          MediaQuery.of(context).viewInsets.bottom + 20,
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    'Filters',
                    style: textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  OutlinedButton.icon(
                    onPressed: () {
                      setState(() {
                        _draft.reset();
                        _draft.type = 'ANIME';
                      });
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: colors.textMuted,
                      side: BorderSide(color: colors.divider),
                      shape: const StadiumBorder(),
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    label: const Text('Reset'),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  _typePill(
                    label: 'Anime',
                    icon: Icons.tv_rounded,
                    selected: _draft.type == 'ANIME',
                    onTap: () => setState(() => _draft.type = 'ANIME'),
                  ),
                  const SizedBox(width: 8),
                  _typePill(
                    label: 'Manga',
                    icon: Icons.menu_book_rounded,
                    selected: _draft.type == 'MANGA',
                    onTap: () => setState(() => _draft.type = 'MANGA'),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _tileRow(
                _filterTile(
                  label: 'Genre',
                  value: _draft.genre,
                  onTap: () => _pickOption(
                    title: 'Genre',
                    current: _draft.genre,
                    options: _genres,
                    onSelected: (v) => _draft.genre = v,
                  ),
                ),
                _filterTile(
                  label: 'Format',
                  value: _draft.format,
                  onTap: () => _pickOption(
                    title: 'Format',
                    current: _draft.format,
                    options: _formats,
                    onSelected: (v) => _draft.format = v,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              _tileRow(
                _filterTile(
                  label: 'Status',
                  value: _draft.status,
                  onTap: () => _pickOption(
                    title: 'Status',
                    current: _draft.status,
                    options: _statuses,
                    onSelected: (v) => _draft.status = v,
                  ),
                ),
                _filterTile(
                  label: 'Season',
                  value: _draft.season,
                  onTap: () => _pickOption(
                    title: 'Season',
                    current: _draft.season,
                    options: _seasons,
                    onSelected: (v) => _draft.season = v,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              _tileRow(
                _filterTile(
                  label: 'Year',
                  value: _draft.seasonYear?.toString(),
                  onTap: () => _pickOption(
                    title: 'Year',
                    current: _draft.seasonYear?.toString(),
                    options: years,
                    onSelected: (v) =>
                        _draft.seasonYear = v == null ? null : int.tryParse(v),
                  ),
                ),
                _filterTile(
                  label: 'Country',
                  value: _draft.countryOfOrigin,
                  onTap: () => _pickOption(
                    title: 'Country',
                    current: _draft.countryOfOrigin,
                    options: _countries,
                    onSelected: (v) => _draft.countryOfOrigin = v,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              _tileRow(
                _filterTile(
                  label: 'Sort',
                  value: _draft.sort,
                  onTap: () => _pickOption(
                    title: 'Sort',
                    current: _draft.sort,
                    options: _sorts,
                    onSelected: (v) => _draft.sort = v,
                  ),
                ),
                const SizedBox.shrink(),
              ),
              const SizedBox(height: 20),
              Text(
                'AniList Rating of $minScore to 100',
                style: textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 10,
                  activeTrackColor: colors.accent,
                  inactiveTrackColor: colors.surfaceAlt,
                  thumbColor: colors.accent,
                  overlayColor: colors.accent.withValues(alpha: 0.2),
                ),
                child: Slider(
                  value: minScore.toDouble(),
                  min: 0,
                  max: 100,
                  divisions: 20,
                  onChanged: (v) {
                    final rounded = v.round();
                    setState(() {
                      _draft.averageScoreGreater = rounded == 0
                          ? null
                          : rounded;
                    });
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (final mark in const [
                      '0%',
                      '20%',
                      '40%',
                      '60%',
                      '80%',
                      '100%',
                    ])
                      Text(
                        mark,
                        style: textTheme.labelSmall?.copyWith(
                          color: colors.textMuted,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Switch(
                    value: _draft.isAdult ?? false,
                    activeThumbColor: colors.accent,
                    onChanged: (v) => setState(() => _draft.isAdult = v),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Include Adult',
                      style: textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: colors.accent,
                      foregroundColor: colors.actionText,
                      shape: const StadiumBorder(),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 12,
                      ),
                    ),
                    onPressed: () {
                      _draft.type ??= 'ANIME';
                      Navigator.of(context).pop(_draft.copy());
                    },
                    child: const Text('Apply'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tileRow(Widget left, Widget right) => Row(
    children: [
      Expanded(child: left),
      const SizedBox(width: 10),
      Expanded(child: right),
    ],
  );

  Widget _typePill({
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final colors = AppColors.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? colors.accent : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? colors.accent : colors.divider,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 16,
              color: selected ? colors.actionText : colors.textMuted,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: selected ? colors.actionText : colors.textMuted,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _filterTile({
    required String label,
    required String? value,
    required VoidCallback onTap,
  }) {
    final colors = AppColors.of(context);
    final hasValue = value != null && value.isNotEmpty;
    return Material(
      color: colors.surfaceAlt,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          height: 46,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: hasValue
                ? Border.all(color: colors.accent.withValues(alpha: 0.7))
                : null,
          ),
          child: Text(
            hasValue ? _prettyOption(value) : label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: hasValue ? colors.accent : colors.textMuted,
              fontWeight: hasValue ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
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
      (_MediaChip.anime, 'Anime', Icons.tv_outlined),
      (_MediaChip.manga, 'Manga', Icons.menu_book_outlined),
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
                separatorBuilder: (context, index) => const SizedBox(width: 8),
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
                            errorBuilder: (context, error, stackTrace) =>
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

  /// Extra filters beyond the Anime/Manga chip selection.
  int get extraFilterCount {
    final fields = [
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
    final requestedSort = sort ?? 'SEARCH_MATCH';
    final effectiveSort = search.isEmpty && requestedSort == 'SEARCH_MATCH'
        ? 'POPULARITY_DESC'
        : requestedSort;

    // AniList treats an explicit null in a *_greater comparison as an error.
    return {
      ...toSafeVariables(search: search),
      'status': ?status,
      'season': ?season,
      'seasonYear': ?seasonYear,
      'countryOfOrigin': ?countryOfOrigin,
      'sort': [effectiveSort],
      'averageScoreGreater': ?averageScoreGreater,
      if (type == 'MANGA')
        'chaptersGreater': ?progressGreater
      else
        'episodesGreater': ?progressGreater,
    };
  }

  Map<String, dynamic> toSafeVariables({required String search}) {
    final hasSearch = search.isNotEmpty;
    return {
      if (hasSearch) 'search': search,
      'type': ?type,
      'genre': ?genre,
      'format': ?format,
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
