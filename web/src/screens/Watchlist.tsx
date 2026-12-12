import React, { memo, useCallback, useEffect, useRef, useState } from 'react';
import { Check, MoreHorizontal, RefreshCw, Tv } from 'lucide-react';
import {
  CurrentListItem,
  fetchWatchlistPage,
  WatchlistPagePhase,
} from '@/services/anilist';
import { useAuth } from '@/auth/AuthContext';

type FeedPhase = WatchlistPagePhase | 'done';
type CacheEntry = {
  userId: number;
  type: 'ANIME' | 'MANGA';
  releasingData: CurrentListItem[];
  finishedData: CurrentListItem[];
  phase: FeedPhase;
  releasingPage: number;
  finishedPage: number;
  updatedAt: number;
};

const CACHE_TTL_MS = 2 * 60 * 1000;
const watchlistFeedCache: Partial<Record<'ANIME' | 'MANGA', CacheEntry>> = {};

const appendUnique = (prev: CurrentListItem[], incoming: CurrentListItem[]) => {
  if (incoming.length === 0) return prev;
  const seen = new Set(prev.map((item) => item.id));
  const next = incoming.filter((item) => !seen.has(item.id));
  return next.length === 0 ? prev : [...prev, ...next];
};

const WatchItem = memo<{ item: CurrentListItem }>(({ item }) => {
  const progressPct =
    item.total > 0 ? Math.min(100, (item.progress / item.total) * 100) : 0;

  return (
    <div className="cv-auto bg-[#151f2e] rounded-lg p-3 flex shadow-lg">
      <div className="w-20 h-28 flex-shrink-0 rounded-md overflow-hidden bg-[#1e2e45]">
        {item.image ? (
          <img
            src={item.image}
            alt={item.title}
            width={80}
            height={112}
            loading="lazy"
            decoding="async"
            className="w-full h-full object-cover"
          />
        ) : (
          <div className="flex h-full w-full items-center justify-center text-xs text-gray-500">
            N/A
          </div>
        )}
      </div>
      <div className="ml-4 flex-1 flex flex-col justify-between min-w-0">
        <div>
          <h3 className="text-sm font-semibold text-gray-100 line-clamp-1">
            {item.title}
          </h3>
          {item.nextEpisode && (
            <p className="text-[10px] text-gray-500 mt-1">
              Next Ep: {item.nextEpisode.number} | {item.nextEpisode.date},{' '}
              {item.nextEpisode.time}
            </p>
          )}
        </div>

        <div className="mt-2">
          <div className="flex justify-end text-[10px] text-gray-500 mb-1">
            {item.progress} / {item.total || '?'}
          </div>
          <div className="w-full bg-[#0b1622] rounded-full h-1">
            <div
              className="bg-[#3db4f2] h-1 rounded-full"
              style={{ width: `${progressPct}%` }}
            />
          </div>
        </div>

        <div className="flex items-center justify-between mt-2">
          <div className="flex items-center space-x-1 bg-[#0b1622] px-2 py-1 rounded text-[#3db4f2] text-xs">
            <span>{item.progress || 0}</span>
            <Check size={12} />
          </div>
          <div className="bg-[#0b1622] p-1.5 rounded">
            <MoreHorizontal size={16} className="text-gray-500" />
          </div>
        </div>
      </div>
    </div>
  );
});
WatchItem.displayName = 'WatchItem';

const SkeletonItem: React.FC = () => (
  <div className="bg-[#151f2e] rounded-lg p-3 flex shadow-lg animate-pulse">
    <div className="w-20 h-28 flex-shrink-0 rounded-md bg-[#223248]" />
    <div className="ml-4 flex-1 flex flex-col justify-between">
      <div>
        <div className="h-4 w-3/4 rounded bg-[#223248]" />
        <div className="mt-2 h-3 w-2/3 rounded bg-[#1c2a3d]" />
      </div>
      <div className="mt-2">
        <div className="mb-2 ml-auto h-3 w-16 rounded bg-[#1c2a3d]" />
        <div className="h-1 w-full rounded bg-[#1c2a3d]" />
      </div>
      <div className="flex items-center justify-between mt-2">
        <div className="h-6 w-12 rounded bg-[#1c2a3d]" />
        <div className="h-6 w-6 rounded bg-[#1c2a3d]" />
      </div>
    </div>
  </div>
);

const Watchlist: React.FC = () => {
  const { isAuthenticated, viewer, login, authError } = useAuth();
  const [contentType, setContentType] = useState<'ANIME' | 'MANGA'>('ANIME');
  const [releasingData, setReleasingData] = useState<CurrentListItem[]>([]);
  const [finishedData, setFinishedData] = useState<CurrentListItem[]>([]);
  const [phase, setPhase] = useState<FeedPhase>('releasing');
  const [initialLoading, setInitialLoading] = useState(false);
  const [loadingMore, setLoadingMore] = useState(false);
  const [watchlistError, setWatchlistError] = useState<string | null>(null);
  const [isRefreshing, setIsRefreshing] = useState(false);
  const [pullDistance, setPullDistance] = useState(0);
  const [pulling, setPulling] = useState(false);

  const feedRef = useRef<{
    phase: FeedPhase;
    releasingPage: number;
    finishedPage: number;
    releasingData: CurrentListItem[];
    finishedData: CurrentListItem[];
  }>({
    phase: 'releasing',
    releasingPage: 0,
    finishedPage: 0,
    releasingData: [],
    finishedData: [],
  });

  const loadingRef = useRef(false);
  const lastLoadAtRef = useRef(0);
  const abortRef = useRef<AbortController | null>(null);
  const scrollRef = useRef<HTMLDivElement | null>(null);
  const sentinelRef = useRef<HTMLDivElement | null>(null);
  const touchStartYRef = useRef(0);
  const pullThreshold = 78;

  const persistCache = useCallback(
    (userId: number, type: 'ANIME' | 'MANGA') => {
      const snap = feedRef.current;
      watchlistFeedCache[type] = {
        userId,
        type,
        releasingData: snap.releasingData,
        finishedData: snap.finishedData,
        phase: snap.phase,
        releasingPage: snap.releasingPage,
        finishedPage: snap.finishedPage,
        updatedAt: Date.now(),
      };
    },
    [],
  );

  const resetFeed = useCallback(() => {
    abortRef.current?.abort();
    abortRef.current = null;
    feedRef.current = {
      phase: 'releasing',
      releasingPage: 0,
      finishedPage: 0,
      releasingData: [],
      finishedData: [],
    };
    setReleasingData([]);
    setFinishedData([]);
    setPhase('releasing');
    setInitialLoading(false);
    setLoadingMore(false);
    setWatchlistError(null);
    loadingRef.current = false;
  }, []);

  const loadNextPage = useCallback(
    async (mode: 'initial' | 'more', targetType: 'ANIME' | 'MANGA') => {
      if (!isAuthenticated || !viewer) return;
      if (loadingRef.current) return;
      if (mode !== 'initial' && feedRef.current.phase === 'done') return;
      if (mode === 'more' && Date.now() - lastLoadAtRef.current < 300) return;

      abortRef.current?.abort();
      const controller = new AbortController();
      abortRef.current = controller;

      loadingRef.current = true;
      lastLoadAtRef.current = Date.now();
      if (mode === 'initial') setInitialLoading(true);
      else setLoadingMore(true);
      setWatchlistError(null);

      try {
        const activePhase: FeedPhase =
          mode === 'initial' ? 'releasing' : feedRef.current.phase;
        const baseReleasingPage =
          mode === 'initial' ? 0 : feedRef.current.releasingPage;
        const baseFinishedPage =
          mode === 'initial' ? 0 : feedRef.current.finishedPage;

        if (activePhase === 'releasing') {
          let pageCursor = baseReleasingPage;
          let hasNextPage = true;
          let collected: CurrentListItem[] = [];
          const lookaheadLimit = mode === 'initial' ? 4 : 2;
          let lookahead = 0;

          while (
            hasNextPage &&
            collected.length === 0 &&
            lookahead < lookaheadLimit
          ) {
            const nextPage = pageCursor + 1;
            const releasingResult = await fetchWatchlistPage({
              userId: viewer.id,
              type: targetType,
              phase: 'releasing',
              page: nextPage,
              perPage: 15,
              signal: controller.signal,
            });

            pageCursor = nextPage;
            hasNextPage = releasingResult.hasNextPage;
            collected = appendUnique(collected, releasingResult.items);
            lookahead += 1;
          }

          if (controller.signal.aborted) return;

          const nextReleasing =
            mode === 'initial'
              ? collected
              : appendUnique(feedRef.current.releasingData, collected);
          const nextPhase: FeedPhase = hasNextPage ? 'releasing' : 'finished';

          feedRef.current = {
            ...feedRef.current,
            releasingData: nextReleasing,
            releasingPage: pageCursor,
            phase: nextPhase,
          };
          setReleasingData(nextReleasing);
          setPhase(nextPhase);
          persistCache(viewer.id, targetType);
          return;
        }

        const nextPage = baseFinishedPage + 1;
        const finishedResult = await fetchWatchlistPage({
          userId: viewer.id,
          type: targetType,
          phase: 'finished',
          page: nextPage,
          perPage: 15,
          signal: controller.signal,
        });

        if (controller.signal.aborted) return;

        const nextFinished = appendUnique(
          feedRef.current.finishedData,
          finishedResult.items,
        );
        const nextPhase: FeedPhase = finishedResult.hasNextPage
          ? 'finished'
          : 'done';

        feedRef.current = {
          ...feedRef.current,
          finishedData: nextFinished,
          finishedPage: nextPage,
          phase: nextPhase,
        };
        setFinishedData(nextFinished);
        setPhase(nextPhase);
        persistCache(viewer.id, targetType);
      } catch (err) {
        if (controller.signal.aborted) return;
        setWatchlistError(
          err instanceof Error ? err.message : 'Failed to load watchlist',
        );
      } finally {
        if (!controller.signal.aborted) {
          loadingRef.current = false;
          setInitialLoading(false);
          setLoadingMore(false);
        }
      }
    },
    [isAuthenticated, persistCache, viewer],
  );

  const hardRefresh = useCallback(async () => {
    if (!isAuthenticated || !viewer) return;
    setIsRefreshing(true);
    delete watchlistFeedCache[contentType];
    resetFeed();
    await loadNextPage('initial', contentType);
    setIsRefreshing(false);
  }, [contentType, isAuthenticated, loadNextPage, resetFeed, viewer]);

  useEffect(() => {
    if (!isAuthenticated || !viewer) {
      resetFeed();
      return;
    }

    const cached = watchlistFeedCache[contentType];
    const hasAnyCachedItems =
      (cached?.releasingData.length || 0) + (cached?.finishedData.length || 0) >
      0;
    const cacheIsFresh = cached
      ? Date.now() - cached.updatedAt < CACHE_TTL_MS
      : false;

    if (
      cached &&
      cached.userId === viewer.id &&
      cacheIsFresh &&
      hasAnyCachedItems
    ) {
      abortRef.current?.abort();
      loadingRef.current = false;
      feedRef.current = {
        phase: cached.phase,
        releasingPage: cached.releasingPage,
        finishedPage: cached.finishedPage,
        releasingData: cached.releasingData,
        finishedData: cached.finishedData,
      };
      setReleasingData(cached.releasingData);
      setFinishedData(cached.finishedData);
      setPhase(cached.phase);
      setInitialLoading(false);
      setLoadingMore(false);
      setWatchlistError(null);
      return;
    }

    resetFeed();
    void loadNextPage('initial', contentType);

    return () => {
      abortRef.current?.abort();
    };
  }, [contentType, isAuthenticated, loadNextPage, resetFeed, viewer]);

  useEffect(() => {
    const root = scrollRef.current;
    const sentinel = sentinelRef.current;
    if (!root || !sentinel || !isAuthenticated || phase === 'done') return;

    const observer = new IntersectionObserver(
      (entries) => {
        if (
          entries[0]?.isIntersecting &&
          !loadingRef.current &&
          feedRef.current.phase !== 'done'
        ) {
          void loadNextPage('more', contentType);
        }
      },
      { root, rootMargin: '0px 0px 260px 0px' },
    );

    observer.observe(sentinel);
    return () => observer.disconnect();
  }, [contentType, isAuthenticated, loadNextPage, phase]);

  const onTouchStart = (e: React.TouchEvent<HTMLDivElement>) => {
    const el = scrollRef.current;
    if (!el) return;
    touchStartYRef.current = e.touches[0].clientY;
    if (el.scrollTop <= 0) {
      setPulling(true);
    }
  };

  const onTouchMove = (e: React.TouchEvent<HTMLDivElement>) => {
    if (!pulling) return;
    const el = scrollRef.current;
    if (!el || el.scrollTop > 0) return;
    const delta = Math.max(0, e.touches[0].clientY - touchStartYRef.current);
    setPullDistance(Math.min(120, delta * 0.55));
  };

  const onTouchEnd = () => {
    if (
      pulling &&
      pullDistance >= pullThreshold &&
      !initialLoading &&
      !loadingMore &&
      !isRefreshing
    ) {
      void hardRefresh();
    }
    setPulling(false);
    setPullDistance(0);
  };

  if (!isAuthenticated) {
    return (
      <div className="flex h-full flex-col items-center justify-center bg-[#0b1622] px-6 text-[#f0f1f1]">
        <h2 className="text-2xl font-bold">Connect AniList</h2>
        <p className="mt-2 text-center text-sm text-gray-400">
          Sign in to sync your watchlist, activities, and notifications.
        </p>
        {authError && (
          <p className="mt-2 text-center text-xs text-red-400">{authError}</p>
        )}
        <button
          onClick={login}
          className="mt-6 inline-flex items-center gap-2 rounded-lg bg-[#3db4f2]/20 px-4 py-2 text-sm font-semibold text-[#3db4f2] hover:bg-[#3db4f2]/30"
        >
          Login with AniList
        </button>
      </div>
    );
  }

  return (
    <div className="relative flex flex-col h-full bg-[#0b1622] text-[#f0f1f1]">
      <div className="flex items-center justify-between px-6 pt-6 pb-2">
        <div className="flex space-x-8">
          <button
            onClick={() => setContentType('ANIME')}
            className={`text-sm font-bold tracking-widest ${
              contentType === 'ANIME'
                ? 'text-white border-b-2 border-[#3db4f2] pb-1'
                : 'text-gray-500'
            }`}
          >
            ANIME
          </button>
          <button
            onClick={() => setContentType('MANGA')}
            className={`text-sm font-bold tracking-widest ${
              contentType === 'MANGA'
                ? 'text-white border-b-2 border-[#3db4f2] pb-1'
                : 'text-gray-500'
            }`}
          >
            MANGA
          </button>
        </div>
        <button
          onClick={() => void hardRefresh()}
          disabled={initialLoading || loadingMore || isRefreshing}
          className="inline-flex items-center gap-2 rounded-md bg-[#11243f] px-3 py-2 text-xs font-semibold text-[#9dc3e8] disabled:opacity-60 hover:bg-[#163151]"
          title={`Refresh ${contentType.toLowerCase()} list`}
        >
          <RefreshCw size={14} className={isRefreshing ? 'animate-spin' : ''} />
          Refresh
        </button>
      </div>

      <div
        ref={scrollRef}
        onTouchStart={onTouchStart}
        onTouchMove={onTouchMove}
        onTouchEnd={onTouchEnd}
        className="watchlist-scroll flex-1 overflow-y-auto px-7 pt-4 pb-24 lg:px-10 lg:pb-8"
      >
        {(pullDistance > 0 || isRefreshing) && (
          <div
            className="mb-2 flex justify-center transition-all"
            style={{
              height: `${isRefreshing ? 34 : Math.min(34, pullDistance / 2)}px`,
            }}
          >
            <p className="text-xs text-[#8fb4d8]">
              {isRefreshing
                ? 'Refreshing...'
                : pullDistance >= pullThreshold
                  ? 'Release to refresh'
                  : 'Pull to refresh'}
            </p>
          </div>
        )}
        <div className="space-y-6">
          <div className="flex items-center justify-center space-x-2 text-[#3db4f2] mb-2">
            <Tv size={24} />
            <span className="font-bold tracking-widest">RELEASING</span>
          </div>
          <div className="space-y-6">
            {initialLoading
              ? Array.from({ length: 3 }, (_, i) => (
                  <SkeletonItem key={`releasing-skeleton-${i}`} />
                ))
              : releasingData.map((item) => (
                  <WatchItem key={item.id} item={item} />
                ))}
            {!initialLoading && !watchlistError && releasingData.length === 0 && (
              <p className="text-xs text-gray-500">No releasing titles found.</p>
            )}
          </div>

          <div className="flex items-center justify-center space-x-2 text-[#3db4f2] mb-2">
            <Check size={20} />
            <span className="font-bold tracking-widest">FINISHED</span>
          </div>
          <div className="space-y-6">
            {initialLoading
              ? Array.from({ length: 2 }, (_, i) => (
                  <SkeletonItem key={`finished-skeleton-${i}`} />
                ))
              : finishedData.map((item) => (
                  <WatchItem key={item.id} item={item} />
                ))}
            {!initialLoading &&
              !watchlistError &&
              finishedData.length === 0 &&
              phase !== 'releasing' && (
                <p className="text-xs text-gray-500">
                  No finished titles found.
                </p>
              )}
            {watchlistError && (
              <p className="text-xs text-red-400">
                Failed to load watchlist: {watchlistError}
              </p>
            )}
            {loadingMore && (
              <div className="space-y-4">
                <SkeletonItem />
                <SkeletonItem />
              </div>
            )}
            <div ref={sentinelRef} className="h-1" />
            {!loadingMore && phase === 'done' && (
              <p className="text-xs text-gray-500 text-center pt-2">
                You have reached the end.
              </p>
            )}
          </div>
        </div>
      </div>
    </div>
  );
};

export default Watchlist;
