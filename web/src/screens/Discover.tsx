import React, { memo, useCallback, useEffect, useMemo, useState } from 'react';
import { ChevronDown, Search, SlidersHorizontal } from 'lucide-react';
import {
  DiscoverFilters,
  DiscoverMediaItem,
  fetchDiscoverSections,
  fetchGenres,
} from '@/services/anilist';

type FilterState = {
  search: string;
  genre: string;
  year: string;
  season: string;
  format: string;
  status: string;
};

const YEAR_OPTIONS = ['Any', '2026', '2025', '2024', '2023', '2022'];
const SEASON_OPTIONS = ['Any', 'WINTER', 'SPRING', 'SUMMER', 'FALL'];
const FORMAT_OPTIONS = [
  'Any',
  'TV',
  'TV_SHORT',
  'MOVIE',
  'ONA',
  'OVA',
  'SPECIAL',
  'MUSIC',
];
const STATUS_OPTIONS = [
  'Any',
  'RELEASING',
  'FINISHED',
  'NOT_YET_RELEASED',
  'HIATUS',
  'CANCELLED',
];

const DiscoverCard = memo<{ item: DiscoverMediaItem }>(({ item }) => (
  <div className="min-w-0">
    <div className="aspect-[3/4] overflow-hidden rounded bg-[#12263f]">
      {item.image ? (
        <img
          src={item.image}
          alt={item.title}
          loading="lazy"
          decoding="async"
          className="h-full w-full object-cover"
        />
      ) : (
        <div className="flex h-full w-full items-center justify-center text-xs text-[#6f93b7]">
          No Cover
        </div>
      )}
    </div>
    <div className="mt-2 flex items-start gap-2">
      <span
        className={`mt-1 inline-block h-3 w-3 shrink-0 rounded-full ${
          item.status === 'RELEASING' ? 'bg-[#f2a166]' : 'bg-[#3db4f2]'
        }`}
      />
      <p className="line-clamp-2 text-sm leading-5 text-[#9ec2e5]">
        {item.title}
      </p>
    </div>
  </div>
));
DiscoverCard.displayName = 'DiscoverCard';

const SkeletonRow: React.FC<{ prefix: string }> = ({ prefix }) => (
  <div className="grid grid-cols-2 gap-5 md:grid-cols-3 xl:grid-cols-6">
    {Array.from({ length: 6 }, (_, idx) => (
      <div key={`${prefix}-${idx}`} className="animate-pulse">
        <div className="aspect-[3/4] rounded bg-[#12263f]" />
        <div className="mt-2 h-4 w-5/6 rounded bg-[#12263f]" />
        <div className="mt-2 h-4 w-3/4 rounded bg-[#12263f]" />
      </div>
    ))}
  </div>
);

const Discover: React.FC = () => {
  const [genres, setGenres] = useState<string[]>([]);
  const [trending, setTrending] = useState<DiscoverMediaItem[]>([]);
  const [popular, setPopular] = useState<DiscoverMediaItem[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [filters, setFilters] = useState<FilterState>({
    search: '',
    genre: '',
    year: '',
    season: '',
    format: '',
    status: '',
  });
  const [debouncedSearch, setDebouncedSearch] = useState('');

  useEffect(() => {
    const controller = new AbortController();
    fetchGenres(50, controller.signal)
      .then((items) => {
        if (!controller.signal.aborted) setGenres(items);
      })
      .catch(() => {
        if (!controller.signal.aborted) setGenres([]);
      });
    return () => controller.abort();
  }, []);

  useEffect(() => {
    const trimmed = filters.search.trim();
    if (trimmed === debouncedSearch) return;
    const timer = setTimeout(() => {
      setDebouncedSearch(trimmed);
    }, 300);
    return () => clearTimeout(timer);
  }, [debouncedSearch, filters.search]);

  const activeFilters = useMemo<DiscoverFilters>(() => {
    const yearNum = Number(filters.year);
    return {
      type: 'ANIME',
      search: debouncedSearch || undefined,
      genre: filters.genre || undefined,
      year: Number.isFinite(yearNum) && yearNum > 0 ? yearNum : undefined,
      season: (filters.season || undefined) as DiscoverFilters['season'],
      format: (filters.format || undefined) as DiscoverFilters['format'],
      status: (filters.status || undefined) as DiscoverFilters['status'],
    };
  }, [
    debouncedSearch,
    filters.format,
    filters.genre,
    filters.season,
    filters.status,
    filters.year,
  ]);

  useEffect(() => {
    const controller = new AbortController();

    const loadDiscoverData = async () => {
      setLoading(true);
      setError(null);
      try {
        const sections = await fetchDiscoverSections(
          activeFilters,
          6,
          controller.signal,
        );

        if (controller.signal.aborted) return;
        setTrending(sections.trending);
        setPopular(sections.popular);
      } catch (err) {
        if (controller.signal.aborted) return;
        setError(
          err instanceof Error ? err.message : 'Failed to load discover data.',
        );
      } finally {
        if (!controller.signal.aborted) setLoading(false);
      }
    };

    void loadDiscoverData();
    return () => controller.abort();
  }, [activeFilters]);

  const handleFilterChange = useCallback(
    (key: keyof FilterState, value: string) => {
      setFilters((prev) => ({ ...prev, [key]: value }));
    },
    [],
  );

  const selectFields = useMemo(
    () => [
      { key: 'genre' as const, label: 'Genres', options: ['Any', ...genres] },
      { key: 'year' as const, label: 'Year', options: YEAR_OPTIONS },
      { key: 'season' as const, label: 'Season', options: SEASON_OPTIONS },
      { key: 'format' as const, label: 'Format', options: FORMAT_OPTIONS },
      { key: 'status' as const, label: 'Airing Status', options: STATUS_OPTIONS },
    ],
    [genres],
  );

  return (
    <div className="h-full overflow-y-auto bg-[#0b1622] px-7 pb-24 pt-8 text-[#f0f1f1] lg:px-10 lg:pb-10">
      <div className="mx-auto w-full max-w-[1280px]">
        <div className="grid grid-cols-1 gap-3 md:grid-cols-3 xl:grid-cols-7">
          <div className="xl:col-span-1">
            <label className="mb-2 block text-xs font-semibold uppercase tracking-widest text-[#9cc2e5]">
              Search
            </label>
            <div className="flex items-center rounded bg-[#11243f] px-3">
              <Search size={15} className="text-[#5a7ea3]" />
              <input
                value={filters.search}
                onChange={(e) => handleFilterChange('search', e.target.value)}
                placeholder="Search"
                className="w-full bg-transparent px-2 py-3 text-sm text-[#d6e9ff] outline-none placeholder:text-[#5a7ea3]"
              />
            </div>
          </div>

          {selectFields.map((item) => (
            <div key={item.key} className="xl:col-span-1">
              <label className="mb-2 block text-xs font-semibold uppercase tracking-widest text-[#9cc2e5]">
                {item.label}
              </label>
              <div className="relative">
                <select
                  value={filters[item.key] || 'Any'}
                  onChange={(e) =>
                    handleFilterChange(
                      item.key,
                      e.target.value === 'Any' ? '' : e.target.value,
                    )
                  }
                  className="w-full appearance-none rounded bg-[#11243f] px-4 py-3 text-sm text-[#9ec2e5] outline-none"
                >
                  {item.options.map((opt) => (
                    <option key={opt} value={opt}>
                      {opt}
                    </option>
                  ))}
                </select>
                <ChevronDown
                  size={16}
                  className="pointer-events-none absolute right-3 top-1/2 -translate-y-1/2 text-[#5a7ea3]"
                />
              </div>
            </div>
          ))}

          <div className="flex items-end xl:col-span-1">
            <button
              className="h-[46px] w-[46px] rounded bg-[#11243f] text-[#8fb4d8] hover:bg-[#163151]"
              aria-label="More filters"
            >
              <SlidersHorizontal size={18} className="mx-auto" />
            </button>
          </div>
        </div>

        <section className="mt-12">
          <div className="mb-4 flex items-center justify-between">
            <h2 className="text-2xl font-bold uppercase tracking-wide text-[#b8d5f2]">
              Trending Now
            </h2>
            <button className="text-sm font-semibold text-[#8fb4d8] hover:text-[#b8d5f2]">
              View All
            </button>
          </div>
          {loading ? (
            <SkeletonRow prefix="trend" />
          ) : (
            <div className="grid grid-cols-2 gap-5 md:grid-cols-3 xl:grid-cols-6">
              {trending.map((item) => (
                <DiscoverCard key={item.id} item={item} />
              ))}
            </div>
          )}
        </section>

        <section className="mt-12">
          <div className="mb-4 flex items-center justify-between">
            <h2 className="text-2xl font-bold uppercase tracking-wide text-[#b8d5f2]">
              Popular This Season
            </h2>
            <button className="text-sm font-semibold text-[#8fb4d8] hover:text-[#b8d5f2]">
              View All
            </button>
          </div>
          {loading ? (
            <SkeletonRow prefix="pop" />
          ) : (
            <div className="grid grid-cols-2 gap-5 md:grid-cols-3 xl:grid-cols-6">
              {popular.map((item) => (
                <DiscoverCard key={item.id} item={item} />
              ))}
            </div>
          )}
        </section>

        {!loading && error && (
          <p className="mt-6 text-sm text-red-400">
            Failed to load discover data: {error}
          </p>
        )}
      </div>
    </div>
  );
};

export default Discover;
