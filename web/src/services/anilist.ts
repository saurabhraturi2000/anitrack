import { Anime, Review } from '@/types';

const ANILIST_API_URL = import.meta.env.DEV
  ? '/api/anilist'
  : (import.meta.env.VITE_ANILIST_GRAPHQL_URL as string | undefined) ||
    'https://graphql.anilist.co';

type GraphQLResponse<T> = {
  data?: T;
  errors?: Array<{ message: string }>;
};

type CacheRecord = {
  value: unknown;
  expiresAt: number;
};

const MAX_CACHE_ENTRIES = 100;
const responseCache = new Map<string, CacheRecord>();
const inFlightRequests = new Map<string, Promise<unknown>>();

const ACCESS_TOKEN_KEY = 'anitrack.auth.access_token';
const EXPIRES_AT_KEY = 'anitrack.auth.expires_at';

const dateFormatter = new Intl.DateTimeFormat(undefined, {
  month: 'short',
  day: 'numeric',
});

const timeFormatter = new Intl.DateTimeFormat(undefined, {
  hour: 'numeric',
  minute: '2-digit',
});

const formatDate = (unixSeconds: number) =>
  dateFormatter.format(unixSeconds * 1000);

const formatTime = (unixSeconds: number) =>
  timeFormatter.format(unixSeconds * 1000);

const readAccessToken = (): string | null => {
  const token = localStorage.getItem(ACCESS_TOKEN_KEY);
  const expiresAtRaw = localStorage.getItem(EXPIRES_AT_KEY);
  if (!token || !expiresAtRaw) return null;
  const expiresAt = Number(expiresAtRaw);
  if (!Number.isFinite(expiresAt) || Date.now() >= expiresAt) {
    return null;
  }
  return token;
};

const sleep = (ms: number, signal?: AbortSignal) =>
  new Promise<void>((resolve, reject) => {
    if (signal?.aborted) {
      reject(new DOMException('Aborted', 'AbortError'));
      return;
    }
    const timer = setTimeout(() => {
      signal?.removeEventListener('abort', onAbort);
      resolve();
    }, ms);
    const onAbort = () => {
      clearTimeout(timer);
      reject(new DOMException('Aborted', 'AbortError'));
    };
    signal?.addEventListener('abort', onAbort, { once: true });
  });

const setCache = (key: string, value: unknown, ttlMs: number) => {
  if (responseCache.size >= MAX_CACHE_ENTRIES) {
    const oldestKey = responseCache.keys().next().value;
    if (oldestKey !== undefined) {
      responseCache.delete(oldestKey);
    }
  }
  responseCache.set(key, { value, expiresAt: Date.now() + ttlMs });
};

const getCached = <T>(key: string): T | null => {
  const entry = responseCache.get(key);
  if (!entry) return null;
  if (Date.now() >= entry.expiresAt) {
    responseCache.delete(key);
    return null;
  }
  return entry.value as T;
};

export const clearAnilistCache = () => {
  responseCache.clear();
  inFlightRequests.clear();
};

export const invalidateAnilistCache = (prefix: string) => {
  for (const key of responseCache.keys()) {
    if (key.startsWith(prefix)) {
      responseCache.delete(key);
    }
  }
};

const cachedFetch = async <T>(
  cacheKey: string,
  ttlMs: number,
  fetcher: () => Promise<T>,
  options: { force?: boolean } = {},
): Promise<T> => {
  if (!options.force) {
    const cached = getCached<T>(cacheKey);
    if (cached !== null) {
      return cached;
    }
    const pending = inFlightRequests.get(cacheKey);
    if (pending) {
      return pending as Promise<T>;
    }
  }

  const promise = fetcher()
    .then((result) => {
      setCache(cacheKey, result, ttlMs);
      return result;
    })
    .finally(() => {
      inFlightRequests.delete(cacheKey);
    });

  inFlightRequests.set(cacheKey, promise);
  return promise;
};

export const anilistRequest = async <T>(
  query: string,
  variables: Record<string, unknown> = {},
  options: { authenticated?: boolean; signal?: AbortSignal } = {},
): Promise<T> => {
  const headers: Record<string, string> = {
    'Content-Type': 'application/json',
    Accept: 'application/json',
  };

  if (options.authenticated) {
    const token = readAccessToken();
    if (!token) {
      throw new Error('AniList authentication required.');
    }
    headers.Authorization = `Bearer ${token}`;
  }

  const maxAttempts = 3;
  let response: Response | null = null;
  let payload: GraphQLResponse<T> | null = null;

  for (let attempt = 1; attempt <= maxAttempts; attempt += 1) {
    try {
      response = await fetch(ANILIST_API_URL, {
        method: 'POST',
        headers,
        signal: options.signal,
        body: JSON.stringify({ query, variables }),
      });
    } catch (err) {
      if (err instanceof DOMException && err.name === 'AbortError') {
        throw err;
      }
      if (attempt < maxAttempts) {
        await sleep(350 * attempt, options.signal);
        continue;
      }
      throw new Error(
        'Network request to AniList failed. Check internet/VPN/firewall and try again.',
      );
    }

    if (response.status === 429 && attempt < maxAttempts) {
      const retryAfterSec = Number(response.headers.get('Retry-After'));
      const waitMs =
        Number.isFinite(retryAfterSec) && retryAfterSec > 0
          ? Math.min(retryAfterSec * 1000, 5000)
          : 700 * attempt;
      await sleep(waitMs, options.signal);
      continue;
    }

    if (response.status >= 500 && attempt < maxAttempts) {
      await sleep(450 * attempt, options.signal);
      continue;
    }

    try {
      payload = (await response.json()) as GraphQLResponse<T>;
    } catch {
      throw new Error(
        `AniList returned a non-JSON response (HTTP ${response.status}).`,
      );
    }
    break;
  }

  if (!response || !payload) {
    throw new Error('AniList request failed.');
  }

  if (response.status === 429) {
    throw new Error('AniList rate limit hit. Please wait a moment and try again.');
  }
  if (!response.ok || payload.errors?.length) {
    const message = payload.errors?.[0]?.message || 'AniList API request failed';
    throw new Error(message);
  }

  if (!payload.data) {
    throw new Error('AniList API returned no data');
  }

  return payload.data;
};

type TrendingAnimeResponse = {
  Page: {
    media: Array<{
      id: number;
      title: {
        romaji?: string | null;
        english?: string | null;
      };
      bannerImage?: string | null;
      coverImage?: {
        large?: string | null;
      } | null;
    }>;
  };
};

export type TrendingAnimeItem = {
  id: string;
  title: string;
  image: string;
};

export type DiscoverMediaItem = {
  id: string;
  title: string;
  image: string;
  status: string;
};

export type DiscoverFilters = {
  type?: 'ANIME' | 'MANGA';
  search?: string;
  genre?: string;
  year?: number;
  season?: 'WINTER' | 'SPRING' | 'SUMMER' | 'FALL';
  format?:
    | 'TV'
    | 'TV_SHORT'
    | 'MOVIE'
    | 'SPECIAL'
    | 'OVA'
    | 'ONA'
    | 'MUSIC'
    | 'MANGA'
    | 'NOVEL'
    | 'ONE_SHOT';
  status?:
    | 'FINISHED'
    | 'RELEASING'
    | 'NOT_YET_RELEASED'
    | 'CANCELLED'
    | 'HIATUS';
};

export const fetchTrendingAnime = async (
  limit = 5,
  signal?: AbortSignal,
): Promise<TrendingAnimeItem[]> => {
  const query =
    'query($perPage:Int!){Page(page:1,perPage:$perPage){media(type:ANIME,isAdult:false,sort:TRENDING_DESC){id title{romaji english}bannerImage coverImage{large}}}}';

  return cachedFetch(`trending:${limit}`, 5 * 60 * 1000, async () => {
    const data = await anilistRequest<TrendingAnimeResponse>(
      query,
      { perPage: limit },
      { signal },
    );
    return data.Page.media.map((item) => ({
      id: String(item.id),
      title: item.title.english || item.title.romaji || 'Untitled',
      image: item.bannerImage || item.coverImage?.large || '',
    }));
  });
};

type GenreCollectionResponse = {
  GenreCollection: string[];
};

export const fetchGenres = async (
  limit = 8,
  signal?: AbortSignal,
): Promise<string[]> => {
  const allGenres = await cachedFetch(
    'genres:all',
    60 * 60 * 1000,
    async () => {
      const data = await anilistRequest<GenreCollectionResponse>(
        'query{GenreCollection}',
        {},
        { signal },
      );
      return data.GenreCollection;
    },
  );
  return allGenres.slice(0, limit);
};

type DiscoverMediaResponse = {
  Page: {
    media: Array<{
      id: number;
      status?: string | null;
      title?: {
        romaji?: string | null;
        english?: string | null;
      } | null;
      coverImage?: {
        large?: string | null;
      } | null;
      bannerImage?: string | null;
    }>;
  };
};

const getCurrentSeasonYear = () => {
  const now = new Date();
  const month = now.getMonth() + 1;
  let season: 'WINTER' | 'SPRING' | 'SUMMER' | 'FALL' = 'WINTER';
  if (month >= 3 && month <= 5) season = 'SPRING';
  else if (month >= 6 && month <= 8) season = 'SUMMER';
  else if (month >= 9 && month <= 11) season = 'FALL';
  return { season, year: now.getFullYear() };
};

const mapDiscoverMedia = (
  items: DiscoverMediaResponse['Page']['media'],
): DiscoverMediaItem[] =>
  items.map((item) => ({
    id: String(item.id),
    title: item.title?.english || item.title?.romaji || 'Untitled',
    image: item.coverImage?.large || item.bannerImage || '',
    status: item.status || 'UNKNOWN',
  }));

type DiscoverSectionsResponse = {
  trending: {
    media: DiscoverMediaResponse['Page']['media'];
  };
  popular: {
    media: DiscoverMediaResponse['Page']['media'];
  };
};

const DISCOVER_SECTIONS_QUERY =
  'query($perPage:Int!,$type:MediaType,$search:String,$genre:String,$seasonYear:Int,$season:MediaSeason,$format:MediaFormat,$status:MediaStatus){trending:Page(page:1,perPage:$perPage){media(type:$type,isAdult:false,search:$search,genre:$genre,seasonYear:$seasonYear,season:$season,format:$format,status:$status,sort:TRENDING_DESC){id status title{romaji english}coverImage{large}}}popular:Page(page:1,perPage:$perPage){media(type:$type,isAdult:false,search:$search,genre:$genre,seasonYear:$seasonYear,season:$season,format:$format,status:$status,sort:POPULARITY_DESC){id status title{romaji english}coverImage{large}}}}';

export const fetchDiscoverSections = async (
  filters: DiscoverFilters = {},
  limit = 6,
  signal?: AbortSignal,
): Promise<{ trending: DiscoverMediaItem[]; popular: DiscoverMediaItem[] }> => {
  const current = getCurrentSeasonYear();
  const variables = {
    perPage: limit,
    type: filters.type || 'ANIME',
    search: filters.search || undefined,
    genre: filters.genre || undefined,
    seasonYear: filters.year || current.year,
    season: filters.season || current.season,
    format: filters.format || undefined,
    status: filters.status || undefined,
  };

  const cacheKey = `discover:${JSON.stringify(variables)}`;
  return cachedFetch(cacheKey, 5 * 60 * 1000, async () => {
    const data = await anilistRequest<DiscoverSectionsResponse>(
      DISCOVER_SECTIONS_QUERY,
      variables,
      { signal },
    );

    return {
      trending: mapDiscoverMedia(data.trending.media),
      popular: mapDiscoverMedia(data.popular.media),
    };
  });
};

type RecentReviewsResponse = {
  Page: {
    reviews: Array<{
      id: number;
      summary?: string | null;
      media?: {
        title?: {
          romaji?: string | null;
          english?: string | null;
        } | null;
        coverImage?: {
          large?: string | null;
        } | null;
      } | null;
    }>;
  };
};

export const fetchRecentReviews = async (limit = 3): Promise<Review[]> => {
  const query =
    'query($perPage:Int!){Page(page:1,perPage:$perPage){reviews(sort:ID_DESC){id summary media{title{romaji english}coverImage{large}}}}}';

  return cachedFetch(`reviews:${limit}`, 5 * 60 * 1000, async () => {
    const data = await anilistRequest<RecentReviewsResponse>(query, {
      perPage: limit,
    });
    return data.Page.reviews.map((review) => ({
      id: String(review.id),
      title:
        review.media?.title?.english ||
        review.media?.title?.romaji ||
        'Untitled Review',
      subtitle: review.summary || 'No summary available.',
      image: review.media?.coverImage?.large || '',
    }));
  });
};

type AiringScheduleResponse = {
  Page: {
    airingSchedules: Array<{
      episode: number;
      airingAt: number;
      media: {
        id: number;
        episodes?: number | null;
        title: {
          romaji?: string | null;
          english?: string | null;
        };
        coverImage?: {
          large?: string | null;
        } | null;
      };
    }>;
  };
};

export const fetchReleasingWatchlist = async (limit = 10): Promise<Anime[]> => {
  const query =
    'query($perPage:Int!){Page(page:1,perPage:$perPage){airingSchedules(sort:TIME,notYetAired:true){episode airingAt media{id episodes title{romaji english}coverImage{large}}}}}';

  return cachedFetch(`airing:${limit}`, 3 * 60 * 1000, async () => {
    const data = await anilistRequest<AiringScheduleResponse>(query, {
      perPage: limit,
    });
    const byMedia = new Map<number, Anime>();

    for (const item of data.Page.airingSchedules) {
      if (byMedia.has(item.media.id)) continue;

      byMedia.set(item.media.id, {
        id: String(item.media.id),
        title: item.media.title.english || item.media.title.romaji || 'Untitled',
        image: item.media.coverImage?.large || '',
        progress: Math.max(0, item.episode - 1),
        total: item.media.episodes || item.episode,
        nextEpisode: {
          number: item.episode,
          date: formatDate(item.airingAt),
          time: formatTime(item.airingAt),
        },
      });
    }

    return Array.from(byMedia.values());
  });
};

export interface CurrentListItem {
  id: string;
  mediaId: number;
  title: string;
  image: string;
  progress: number;
  total: number;
  status: 'RELEASING' | 'FINISHED' | 'OTHER';
  nextEpisode?: {
    number: number;
    date: string;
    time: string;
  };
}

export type WatchlistPagePhase = 'releasing' | 'finished';

export interface WatchlistPageResult {
  items: CurrentListItem[];
  hasNextPage: boolean;
}

type WatchlistEntry = {
  id: number;
  progress?: number | null;
  media?: {
    id: number;
    status?: string | null;
    episodes?: number | null;
    chapters?: number | null;
    title?: {
      romaji?: string | null;
      english?: string | null;
    } | null;
    coverImage?: {
      large?: string | null;
    } | null;
    nextAiringEpisode?: {
      episode?: number | null;
      airingAt?: number | null;
    } | null;
  } | null;
};

type WatchlistPageResponse = {
  Page?: {
    pageInfo?: {
      hasNextPage?: boolean | null;
    } | null;
    mediaList?: WatchlistEntry[] | null;
  } | null;
};

const mapCurrentListItems = (
  entries: WatchlistEntry[],
  type: 'ANIME' | 'MANGA',
): CurrentListItem[] => {
  const result: CurrentListItem[] = [];
  for (const entry of entries) {
    const media = entry.media;
    if (!media?.id) continue;
    const next = media.nextAiringEpisode;
    const total = type === 'MANGA' ? media.chapters || 0 : media.episodes || 0;

    result.push({
      id: String(entry.id),
      mediaId: media.id,
      title: media.title?.english || media.title?.romaji || 'Untitled',
      image: media.coverImage?.large || '',
      progress: entry.progress || 0,
      total,
      status:
        media.status === 'RELEASING'
          ? 'RELEASING'
          : media.status === 'FINISHED'
            ? 'FINISHED'
            : 'OTHER',
      nextEpisode:
        next?.episode && next?.airingAt
          ? {
              number: next.episode,
              date: formatDate(next.airingAt),
              time: formatTime(next.airingAt),
            }
          : undefined,
    });
  }
  return result;
};

const WATCHLIST_PAGE_QUERY =
  'query($userId:Int,$type:MediaType,$status:MediaListStatus,$page:Int,$perPage:Int){Page(page:$page,perPage:$perPage){pageInfo{hasNextPage}mediaList(userId:$userId,type:$type,status:$status,sort:UPDATED_TIME_DESC){id progress media{id status episodes chapters title{english romaji}nextAiringEpisode{episode airingAt}coverImage{large}}}}}';

export const fetchWatchlistPage = async (args: {
  userId: number;
  type: 'ANIME' | 'MANGA';
  phase: WatchlistPagePhase;
  page: number;
  perPage?: number;
  signal?: AbortSignal;
}): Promise<WatchlistPageResult> => {
  const status = args.phase === 'releasing' ? 'CURRENT' : 'COMPLETED';
  const data = await anilistRequest<WatchlistPageResponse>(
    WATCHLIST_PAGE_QUERY,
    {
      userId: args.userId,
      type: args.type,
      status,
      page: args.page,
      perPage: args.perPage || 15,
    },
    { authenticated: true, signal: args.signal },
  );

  const entries = data.Page?.mediaList || [];
  return {
    items: mapCurrentListItems(entries, args.type),
    hasNextPage: data.Page?.pageInfo?.hasNextPage === true,
  };
};

export interface ActivityFeedItem {
  id: string;
  title: string;
  subtitle: string;
  image?: string;
  createdAt?: number;
  kind: 'anime' | 'manga' | 'text' | 'message' | 'other';
}

type RecentActivitiesResponse = {
  Page: {
    activities: Array<{
      __typename?: string;
      id: number;
      createdAt?: number;
      status?: string | null;
      progress?: string | number | null;
      text?: string | null;
      message?: string | null;
      user?: {
        name?: string | null;
        avatar?: { large?: string | null } | null;
      } | null;
      messenger?: {
        name?: string | null;
        avatar?: { large?: string | null } | null;
      } | null;
      media?: {
        type?: 'ANIME' | 'MANGA' | null;
        title?: {
          english?: string | null;
          romaji?: string | null;
        } | null;
        coverImage?: {
          large?: string | null;
        } | null;
      } | null;
    }>;
  };
};

const sanitize = (value?: string | null) =>
  value?.replace(/\s+/g, ' ').trim() || '';

const RECENT_ACTIVITIES_QUERY =
  'query($userId:Int!,$perPage:Int!){Page(page:1,perPage:$perPage){activities(userId:$userId,sort:ID_DESC){__typename ...on ListActivity{id status progress createdAt media{type title{romaji english}coverImage{large}}}...on TextActivity{id text(asHtml:false)createdAt user{name avatar{large}}}...on MessageActivity{id message(asHtml:false)createdAt messenger{name avatar{large}}}}}}';

export const fetchRecentActivities = async (
  userId: number,
  limit = 20,
  signal?: AbortSignal,
): Promise<ActivityFeedItem[]> =>
  cachedFetch(`activities:${userId}:${limit}`, 2 * 60 * 1000, async () => {
    const data = await anilistRequest<RecentActivitiesResponse>(
      RECENT_ACTIVITIES_QUERY,
      { userId, perPage: limit },
      { authenticated: true, signal },
    );

    return data.Page.activities.map((item) => {
      const type = item.__typename || '';

      if (type === 'ListActivity') {
        const mediaTitle =
          item.media?.title?.english ||
          item.media?.title?.romaji ||
          'Updated list';
        const status = sanitize(item.status);
        const progress = sanitize(String(item.progress || ''));

        return {
          id: String(item.id),
          title: mediaTitle,
          subtitle: [status, progress].filter(Boolean).join(' '),
          image: item.media?.coverImage?.large || undefined,
          createdAt: item.createdAt,
          kind: item.media?.type === 'MANGA' ? 'manga' : 'anime',
        };
      }

      if (type === 'TextActivity') {
        return {
          id: String(item.id),
          title: item.user?.name || 'Text activity',
          subtitle: sanitize(item.text) || 'Posted an update',
          image: item.user?.avatar?.large || undefined,
          createdAt: item.createdAt,
          kind: 'text',
        };
      }

      if (type === 'MessageActivity') {
        return {
          id: String(item.id),
          title: item.messenger?.name || 'Message',
          subtitle: sanitize(item.message) || 'Sent a message',
          image: item.messenger?.avatar?.large || undefined,
          createdAt: item.createdAt,
          kind: 'message',
        };
      }

      return {
        id: String(item.id),
        title: 'Activity',
        subtitle: 'Recent update',
        createdAt: item.createdAt,
        kind: 'other',
      };
    });
  });

export interface NotificationFeedItem {
  id: string;
  title: string;
  subtitle: string;
  image?: string;
  createdAt?: number;
  type: string;
}

type NotificationsResponse = {
  Page: {
    notifications: Array<{
      __typename?: string;
      id: number;
      type?: string;
      createdAt?: number;
      episode?: number | null;
      context?: string | null;
      deletedMediaTitle?: string | null;
      user?: {
        name?: string | null;
        avatar?: { large?: string | null } | null;
      } | null;
      media?: {
        title?: {
          english?: string | null;
          romaji?: string | null;
        } | null;
        coverImage?: {
          large?: string | null;
        } | null;
      } | null;
      thread?: {
        title?: string | null;
      } | null;
    }>;
  };
};

const NOTIFICATIONS_QUERY =
  'query($page:Int!,$perPage:Int!){Page(page:$page,perPage:$perPage){notifications(resetNotificationCount:false){__typename ...on AiringNotification{id type createdAt episode media{title{english romaji}coverImage{large}}}...on FollowingNotification{id type createdAt user{name avatar{large}}}...on ActivityLikeNotification{id type createdAt user{name avatar{large}}}...on ActivityReplyLikeNotification{id type createdAt user{name avatar{large}}}...on ActivityReplyNotification{id type createdAt user{name avatar{large}}}...on ActivityMentionNotification{id type createdAt user{name avatar{large}}}...on ThreadCommentReplyNotification{id type createdAt user{name avatar{large}}thread{title}}...on ThreadCommentMentionNotification{id type createdAt user{name avatar{large}}thread{title}}...on MediaDataChangeNotification{id type createdAt context media{title{english romaji}coverImage{large}}}...on RelatedMediaAdditionNotification{id type createdAt context media{title{english romaji}coverImage{large}}}...on MediaDeletionNotification{id type createdAt context deletedMediaTitle}}}}';

export const fetchNotifications = async (
  limit = 20,
  signal?: AbortSignal,
): Promise<NotificationFeedItem[]> =>
  cachedFetch(`notifications:${limit}`, 2 * 60 * 1000, async () => {
    const data = await anilistRequest<NotificationsResponse>(
      NOTIFICATIONS_QUERY,
      { page: 1, perPage: limit },
      { authenticated: true, signal },
    );

    return data.Page.notifications.map((item) => {
      const mediaTitle =
        item.media?.title?.english ||
        item.media?.title?.romaji ||
        item.deletedMediaTitle ||
        'Media update';
      const image =
        item.user?.avatar?.large || item.media?.coverImage?.large || undefined;
      const userName = item.user?.name || 'Someone';
      const type = item.type || '';

      let subtitle = 'New notification';
      if (type === 'AIRING') {
        subtitle = item.episode
          ? `Episode ${item.episode} is now available.`
          : 'New episode aired.';
      } else if (type === 'FOLLOWING') {
        subtitle = 'Started following you.';
      } else if (type.includes('LIKE')) {
        subtitle = 'Liked your activity.';
      } else if (type.includes('ACTIVITY')) {
        subtitle = 'Interacted with your activity.';
      } else if (type.includes('THREAD')) {
        subtitle = item.thread?.title
          ? `${userName} on "${item.thread.title}"`
          : 'Thread interaction.';
      } else if (item.context) {
        subtitle = item.context;
      }

      return {
        id: String(item.id),
        title: type === 'AIRING' ? mediaTitle : userName || mediaTitle,
        subtitle,
        image,
        createdAt: item.createdAt,
        type,
      };
    });
  });

export interface ProfileGenreItem {
  genre: string;
  count: number;
}

export interface ProfileStatSummary {
  count: number;
  meanScore: number;
  minutesWatched?: number;
  episodesWatched?: number;
  chaptersRead?: number;
  volumesRead?: number;
  genres: ProfileGenreItem[];
}

export interface ProfileActivityItem {
  id: string;
  title: string;
  subtitle: string;
  image?: string;
  createdAt: number;
}

export interface ProfileOverviewData {
  anime: ProfileStatSummary;
  manga: ProfileStatSummary;
  activities: ProfileActivityItem[];
  historyTimestamps: number[];
}

export interface ProfileAnimeListItem {
  id: string;
  mediaId: number;
  title: string;
  image: string;
  progress: number;
  total: number;
  format: string;
  score: number;
  status:
    | 'CURRENT'
    | 'COMPLETED'
    | 'PAUSED'
    | 'DROPPED'
    | 'PLANNING'
    | 'REPEATING'
    | 'OTHER';
}

export interface ProfileAnimeListData {
  all: ProfileAnimeListItem[];
  watching: ProfileAnimeListItem[];
  completed: ProfileAnimeListItem[];
  paused: ProfileAnimeListItem[];
  dropped: ProfileAnimeListItem[];
  planning: ProfileAnimeListItem[];
}

type ProfileAnimeListResponse = {
  MediaListCollection?: {
    lists?: Array<{
      entries?: Array<{
        id: number;
        progress?: number | null;
        score?: number | null;
        status?: string | null;
        media?: {
          id: number;
          format?: string | null;
          episodes?: number | null;
          title?: {
            english?: string | null;
            romaji?: string | null;
          } | null;
          coverImage?: {
            large?: string | null;
          } | null;
        } | null;
      }> | null;
    }> | null;
  } | null;
};

const PROFILE_ANIME_LIST_QUERY =
  'query($userId:Int){MediaListCollection(userId:$userId,type:ANIME){lists{entries{id status progress score media{id format episodes title{english romaji}coverImage{large}}}}}}';

export const fetchProfileAnimeList = async (
  userId: number,
  signal?: AbortSignal,
): Promise<ProfileAnimeListData> =>
  cachedFetch(`profile:animeList:${userId}`, 3 * 60 * 1000, async () => {
    const data = await anilistRequest<ProfileAnimeListResponse>(
      PROFILE_ANIME_LIST_QUERY,
      { userId },
      { authenticated: true, signal },
    );

    const all: ProfileAnimeListItem[] = [];
    const watching: ProfileAnimeListItem[] = [];
    const completed: ProfileAnimeListItem[] = [];
    const paused: ProfileAnimeListItem[] = [];
    const dropped: ProfileAnimeListItem[] = [];
    const planning: ProfileAnimeListItem[] = [];

    for (const list of data.MediaListCollection?.lists || []) {
      for (const entry of list.entries || []) {
        if (!entry.media?.id) continue;
        const statusRaw = entry.status || 'OTHER';
        const status: ProfileAnimeListItem['status'] =
          statusRaw === 'CURRENT' ||
          statusRaw === 'COMPLETED' ||
          statusRaw === 'PAUSED' ||
          statusRaw === 'DROPPED' ||
          statusRaw === 'PLANNING' ||
          statusRaw === 'REPEATING'
            ? statusRaw
            : 'OTHER';

        const item: ProfileAnimeListItem = {
          id: String(entry.id),
          mediaId: entry.media.id,
          title:
            entry.media.title?.english ||
            entry.media.title?.romaji ||
            'Untitled',
          image: entry.media.coverImage?.large || '',
          progress: entry.progress || 0,
          total: entry.media.episodes || 0,
          format: entry.media.format || '-',
          score: entry.score || 0,
          status,
        };

        all.push(item);
        if (status === 'CURRENT') watching.push(item);
        else if (status === 'COMPLETED') completed.push(item);
        else if (status === 'PAUSED') paused.push(item);
        else if (status === 'DROPPED') dropped.push(item);
        else if (status === 'PLANNING') planning.push(item);
      }
    }

    return { all, watching, completed, paused, dropped, planning };
  });

type ProfileOverviewResponse = {
  User?: {
    statistics?: {
      anime?: {
        count?: number | null;
        meanScore?: number | null;
        minutesWatched?: number | null;
        episodesWatched?: number | null;
        genres?: Array<{
          genre?: string | null;
          count?: number | null;
        }> | null;
      } | null;
      manga?: {
        count?: number | null;
        meanScore?: number | null;
        chaptersRead?: number | null;
        volumesRead?: number | null;
        genres?: Array<{
          genre?: string | null;
          count?: number | null;
        }> | null;
      } | null;
    } | null;
  } | null;
  recent: {
    activities: Array<{
      __typename?: string;
      id: number;
      createdAt?: number | null;
      status?: string | null;
      progress?: string | number | null;
      text?: string | null;
      message?: string | null;
      user?: {
        name?: string | null;
        avatar?: { large?: string | null } | null;
      } | null;
      messenger?: {
        name?: string | null;
        avatar?: { large?: string | null } | null;
      } | null;
      media?: {
        title?: {
          english?: string | null;
          romaji?: string | null;
        } | null;
        coverImage?: {
          large?: string | null;
        } | null;
      } | null;
    }>;
  };
  history: {
    activities: Array<{
      __typename?: string;
      createdAt?: number | null;
    }>;
  };
};

const PROFILE_OVERVIEW_QUERY =
  'query($userId:Int!,$recentPerPage:Int!,$historyPerPage:Int!){User(id:$userId){statistics{anime{count meanScore minutesWatched episodesWatched genres(sort:COUNT_DESC){genre count}}manga{count meanScore chaptersRead volumesRead genres(sort:COUNT_DESC){genre count}}}}recent:Page(page:1,perPage:$recentPerPage){activities(userId:$userId,sort:ID_DESC){__typename ...on ListActivity{id status progress createdAt media{title{english romaji}coverImage{large}}}...on TextActivity{id text(asHtml:false)createdAt user{name avatar{large}}}...on MessageActivity{id message(asHtml:false)createdAt messenger{name avatar{large}}}}}history:Page(page:1,perPage:$historyPerPage){activities(userId:$userId,sort:ID_DESC){__typename ...on ListActivity{createdAt}...on TextActivity{createdAt}...on MessageActivity{createdAt}}}}';

export const fetchProfileOverview = async (
  userId: number,
  options: {
    recentPerPage?: number;
    historyPerPage?: number;
    signal?: AbortSignal;
  } = {},
): Promise<ProfileOverviewData> => {
  const recentPerPage = options.recentPerPage ?? 8;
  const historyPerPage = options.historyPerPage ?? 250;

  return cachedFetch(
    `profile:overview:${userId}:${recentPerPage}:${historyPerPage}`,
    3 * 60 * 1000,
    async () => {
      const data = await anilistRequest<ProfileOverviewResponse>(
        PROFILE_OVERVIEW_QUERY,
        { userId, recentPerPage, historyPerPage },
        { authenticated: true, signal: options.signal },
      );

      const animeStats = data.User?.statistics?.anime;
      const mangaStats = data.User?.statistics?.manga;

      const mapGenres = (
        genres?: Array<{ genre?: string | null; count?: number | null }> | null,
      ): ProfileGenreItem[] =>
        (genres || [])
          .filter((item): item is { genre: string; count: number } =>
            Boolean(item.genre && item.count),
          )
          .slice(0, 8);

      const activities: ProfileActivityItem[] = [];
      for (const item of data.recent.activities) {
        const createdAt = item.createdAt || 0;
        if (createdAt <= 0) continue;
        const type = item.__typename || '';

        if (type === 'ListActivity') {
          const title =
            item.media?.title?.english ||
            item.media?.title?.romaji ||
            'List update';
          const status = sanitize(item.status);
          const progress = sanitize(String(item.progress || ''));
          activities.push({
            id: String(item.id),
            title,
            subtitle: [status, progress].filter(Boolean).join(' '),
            image: item.media?.coverImage?.large || undefined,
            createdAt,
          });
        } else if (type === 'TextActivity') {
          activities.push({
            id: String(item.id),
            title: item.user?.name || 'Status',
            subtitle: sanitize(item.text) || 'Posted a status.',
            image: item.user?.avatar?.large || undefined,
            createdAt,
          });
        } else if (type === 'MessageActivity') {
          activities.push({
            id: String(item.id),
            title: item.messenger?.name || 'Message',
            subtitle: sanitize(item.message) || 'Sent a message.',
            image: item.messenger?.avatar?.large || undefined,
            createdAt,
          });
        } else {
          activities.push({
            id: String(item.id),
            title: 'Activity',
            subtitle: 'Recent update',
            createdAt,
          });
        }
      }

      const historyTimestamps: number[] = [];
      for (const item of data.history.activities) {
        if (item.createdAt && item.createdAt > 0) {
          historyTimestamps.push(item.createdAt);
        }
      }

      return {
        anime: {
          count: animeStats?.count || 0,
          meanScore: animeStats?.meanScore || 0,
          minutesWatched: animeStats?.minutesWatched || 0,
          episodesWatched: animeStats?.episodesWatched || 0,
          genres: mapGenres(animeStats?.genres),
        },
        manga: {
          count: mangaStats?.count || 0,
          meanScore: mangaStats?.meanScore || 0,
          chaptersRead: mangaStats?.chaptersRead || 0,
          volumesRead: mangaStats?.volumesRead || 0,
          genres: mapGenres(mangaStats?.genres),
        },
        activities,
        historyTimestamps,
      };
    },
  );
};
