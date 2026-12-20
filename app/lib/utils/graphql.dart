abstract class GqlQuery {
  static const String viewer = r'''
query ViewerProfile {
  Viewer {
    id
    name
    avatar {
      large
    }
    bannerImage
  }
}
''';

  static const String _discoverMediaFields = r'''
      id
      title {
        romaji
        english
      }
      coverImage {
        large
      }
      bannerImage
      format
      duration
      startDate {
        day
        month
        year
      }
      episodes
      averageScore
      popularity
      status
      nextAiringEpisode {
        episode
        airingAt
      }
  ''';

  static const String discoverAnimeSections =
      r'''
query DiscoverAnimeSections(
  $currentSeason: MediaSeason
  $currentYear: Int
  $nextSeason: MediaSeason
  $nextYear: Int
) {
  trending: Page(page: 1, perPage: 12) {
    media(type: ANIME, sort: TRENDING_DESC, isAdult: false) {
''' +
      _discoverMediaFields +
      r'''
    }
  }
  popular: Page(page: 1, perPage: 12) {
    media(type: ANIME, sort: POPULARITY_DESC, season: $currentSeason, seasonYear: $currentYear, isAdult: false) {
''' +
      _discoverMediaFields +
      r'''
    }
  }
  releases: Page(page: 1, perPage: 12) {
    media(
      type: ANIME
      sort: POPULARITY_DESC
      status: RELEASING
      season: $currentSeason
      seasonYear: $currentYear
      isAdult: false
    ) {
''' +
      _discoverMediaFields +
      r'''
    }
  }
  upcoming: Page(page: 1, perPage: 12) {
    media(
      type: ANIME
      sort: START_DATE
      season: $nextSeason
      seasonYear: $nextYear
      status: NOT_YET_RELEASED
      isAdult: false
    ) {
''' +
      _discoverMediaFields +
      r'''
    }
  }
}''';

  static const String discoverMangaSections =
      r'''
query DiscoverMangaSections {
  trending: Page(page: 1, perPage: 12) {
    media(type: MANGA, sort: TRENDING_DESC, isAdult: false) {
''' +
      _discoverMediaFields +
      r'''
    }
  }
  popular: Page(page: 1, perPage: 12) {
    media(type: MANGA, sort: POPULARITY_DESC, isAdult: false) {
''' +
      _discoverMediaFields +
      r'''
    }
  }
  releases: Page(page: 1, perPage: 12) {
    media(type: MANGA, sort: POPULARITY_DESC, status: RELEASING, isAdult: false) {
''' +
      _discoverMediaFields +
      r'''
    }
  }
}''';

  static const String getTrendingAnime =
      r'''query {
  Page(page: 1, perPage: 12) {
    media(type: ANIME, sort: TRENDING_DESC, isAdult: false) {
''' +
      _discoverMediaFields +
      r'''
    }
  }
}''';

  static const String getPopularAnime =
      r'''query($season: MediaSeason, $seasonYear: Int) {
  Page(page: 1, perPage: 12) {
    media(type: ANIME, sort: POPULARITY_DESC, season: $season, seasonYear: $seasonYear, isAdult: false) {
''' +
      _discoverMediaFields +
      r'''
    }
  }
}''';

  static const String upcomingAnime =
      r'''query($season: MediaSeason, $seasonYear: Int) {
  Page(page: 1, perPage: 12) {
    media(
      type: ANIME
      sort: START_DATE
      season: $season
      seasonYear: $seasonYear
      status: NOT_YET_RELEASED
      isAdult: false
    ) {
''' +
      _discoverMediaFields +
      r'''
    }
  }
}''';

  static const String trendingManga =
      r'''query {
  Page(page: 1, perPage: 12) {
    media(type: MANGA, sort: TRENDING_DESC, isAdult: false) {
''' +
      _discoverMediaFields +
      r'''
    }
  }
}''';

  static const String popularManga =
      r'''query {
  Page(page: 1, perPage: 12) {
    media(type: MANGA, sort: POPULARITY_DESC, isAdult: false) {
''' +
      _discoverMediaFields +
      r'''
    }
  }
}''';

  static const String currentAnimes = r'''
query MediaListCollection(
  $type: MediaType
  $status: MediaListStatus
  $userId: Int
) {
  MediaListCollection(type: $type, status: $status, userId: $userId) {
    lists {
      entries {
        id
        media {
          id
          title {
            english
            romaji
          }
          nextAiringEpisode {
            episode
            airingAt
          }
          coverImage {
            large
          }
          episodes
          status
        }
        progress
      }
    }
  }
}
''';

  static const String recentActivities = r'''
query RecentActivities($userId: Int) {
  Page(page: 1, perPage: 20) {
    activities(userId: $userId, sort: ID_DESC) {
      __typename
      ... on ListActivity {
        id
        status
        progress
        createdAt
        media {
          type
          title {
            romaji
            english
          }
          coverImage {
            large
          }
        }
      }
      ... on TextActivity {
        id
        text(asHtml: false)
        createdAt
        user {
          name
          avatar {
            large
          }
        }
      }
      ... on MessageActivity {
        id
        message(asHtml: false)
        createdAt
        messenger {
          name
          avatar {
            large
          }
        }
      }
    }
  }
}
''';

  static const String currentMangaPage = r'''
query CurrentMangaPage($userId: Int, $page: Int, $perPage: Int, $status: MediaListStatus) {
  Page(page: $page, perPage: $perPage) {
    pageInfo {
      currentPage
      hasNextPage
    }
    mediaList(
      userId: $userId
      type: MANGA
      status: $status
      sort: UPDATED_TIME_DESC
    ) {
      id
      progress
      media {
        id
        title {
          english
          romaji
        }
        coverImage {
          large
        }
        chapters
        status
      }
    }
  }
}
''';

  static const String saveMediaListEntry = r'''
mutation SaveMediaListEntry(
  $mediaId: Int
  $progress: Int
  $status: MediaListStatus
  $scoreRaw: Int
) {
  SaveMediaListEntry(
    mediaId: $mediaId
    progress: $progress
    status: $status
    scoreRaw: $scoreRaw
  ) {
    id
    progress
    status
  }
}
''';

  static const String toggleFavourite = r'''
mutation ToggleFavourite($animeId: Int, $mangaId: Int) {
  ToggleFavourite(animeId: $animeId, mangaId: $mangaId) {
    __typename
  }
}
''';

  static const String deleteMediaListEntry = r'''
mutation DeleteMediaListEntry($id: Int) {
  DeleteMediaListEntry(id: $id) {
    deleted
  }
}
''';

  static const String mediaDetails = r'''
query MediaDetails($id: Int) {
  Media(id: $id) {
    id
    type
    format
    status
    episodes
    chapters
    volumes
    duration
    averageScore
    meanScore
    popularity
    favourites
    isFavourite
    siteUrl
    source
    season
    seasonYear
    description(asHtml: false)
    genres
    coverImage {
      extraLarge
      large
      color
    }
    bannerImage
    title {
      english
      romaji
      native
    }
    startDate {
      day
      month
      year
    }
    endDate {
      day
      month
      year
    }
    nextAiringEpisode {
      episode
      airingAt
    }
    studios(isMain: true) {
      nodes {
        name
      }
    }
    staff(sort: [RELEVANCE], perPage: 3) {
      edges {
        role
        node {
          name {
            full
          }
        }
      }
    }
    externalLinks {
      site
      url
      type
      language
      color
    }
    streamingEpisodes {
      title
      thumbnail
      url
    }
    characters(sort: [ROLE, RELEVANCE], perPage: 12) {
      edges {
        role
        node {
          name {
            full
          }
          image {
            medium
          }
        }
        voiceActors(language: JAPANESE, sort: [RELEVANCE]) {
          name {
            full
          }
          image {
            medium
          }
        }
      }
    }
    relations {
      edges {
        relationType(version: 2)
        node {
          ...DetailCard
        }
      }
    }
    recommendations(sort: [RATING_DESC], perPage: 12) {
      nodes {
        mediaRecommendation {
          ...DetailCard
        }
      }
    }
    mediaListEntry {
      id
      status
      progress
      score(format: POINT_100)
    }
  }
}

fragment DetailCard on Media {
  id
  type
  format
  status
  episodes
  chapters
  seasonYear
  averageScore
  startDate {
    year
  }
  title {
    english
    romaji
  }
  coverImage {
    large
  }
  mediaListEntry {
    status
  }
}
''';

  static const String userAiringSchedule = r'''
query UserAiringSchedule($mediaIds: [Int], $start: Int, $end: Int) {
  Page(page: 1, perPage: 50) {
    airingSchedules(
      mediaId_in: $mediaIds
      airingAt_greater: $start
      airingAt_lesser: $end
      sort: [TIME]
    ) {
      id
      airingAt
      episode
      mediaId
      media {
        id
        format
        episodes
        bannerImage
        coverImage {
          large
        }
        title {
          english
          romaji
        }
        mediaListEntry {
          id
          status
          progress
        }
      }
    }
  }
}
''';

  static const String notifications = r'''
query NotificationsPage($page: Int, $perPage: Int) {
  Page(page: $page, perPage: $perPage) {
    notifications(resetNotificationCount: false) {
      __typename
      ... on AiringNotification {
        id
        type
        createdAt
        episode
        media {
          title {
            english
            romaji
          }
          coverImage {
            large
          }
        }
      }
      ... on FollowingNotification {
        id
        type
        createdAt
        user {
          name
          avatar {
            large
          }
        }
      }
      ... on ActivityMessageNotification {
        id
        type
        createdAt
        user {
          name
          avatar {
            large
          }
        }
      }
      ... on ActivityMentionNotification {
        id
        type
        createdAt
        user {
          name
          avatar {
            large
          }
        }
      }
      ... on ActivityReplyNotification {
        id
        type
        createdAt
        user {
          name
          avatar {
            large
          }
        }
      }
      ... on ActivityReplySubscribedNotification {
        id
        type
        createdAt
        user {
          name
          avatar {
            large
          }
        }
      }
      ... on ActivityLikeNotification {
        id
        type
        createdAt
        user {
          name
          avatar {
            large
          }
        }
      }
      ... on ActivityReplyLikeNotification {
        id
        type
        createdAt
        user {
          name
          avatar {
            large
          }
        }
      }
      ... on ThreadCommentMentionNotification {
        id
        type
        createdAt
        user {
          name
          avatar {
            large
          }
        }
        thread {
          title
        }
      }
      ... on ThreadCommentReplyNotification {
        id
        type
        createdAt
        user {
          name
          avatar {
            large
          }
        }
        thread {
          title
        }
      }
      ... on ThreadCommentSubscribedNotification {
        id
        type
        createdAt
        user {
          name
          avatar {
            large
          }
        }
        thread {
          title
        }
      }
      ... on ThreadCommentLikeNotification {
        id
        type
        createdAt
        user {
          name
          avatar {
            large
          }
        }
        thread {
          title
        }
      }
      ... on ThreadLikeNotification {
        id
        type
        createdAt
        user {
          name
          avatar {
            large
          }
        }
        thread {
          title
        }
      }
      ... on RelatedMediaAdditionNotification {
        id
        type
        createdAt
        context
        media {
          title {
            english
            romaji
          }
          coverImage {
            large
          }
        }
      }
      ... on MediaDataChangeNotification {
        id
        type
        createdAt
        context
        reason
        media {
          title {
            english
            romaji
          }
          coverImage {
            large
          }
        }
      }
      ... on MediaMergeNotification {
        id
        type
        createdAt
        context
        media {
          title {
            english
            romaji
          }
          coverImage {
            large
          }
        }
      }
      ... on MediaDeletionNotification {
        id
        type
        createdAt
        context
        deletedMediaTitle
      }
    }
  }
}
''';

  static const String searchMedia = r'''
query SearchMedia(
  $search: String
  $type: MediaType
  $genre: String
  $format: MediaFormat
  $status: MediaStatus
  $season: MediaSeason
  $seasonYear: Int
  $countryOfOrigin: CountryCode
  $sort: [MediaSort]
  $averageScoreGreater: Int
  $episodesGreater: Int
  $chaptersGreater: Int
  $isAdult: Boolean
  $page: Int
  $perPage: Int
) {
  Page(page: $page, perPage: $perPage) {
    media(
      search: $search
      type: $type
      genre: $genre
      format: $format
      status: $status
      season: $season
      seasonYear: $seasonYear
      countryOfOrigin: $countryOfOrigin
      sort: $sort
      averageScore_greater: $averageScoreGreater
      episodes_greater: $episodesGreater
      chapters_greater: $chaptersGreater
      isAdult: $isAdult
    ) {
      id
      type
      format
      status
      episodes
      chapters
      duration
      startDate {
        year
      }
      coverImage {
        large
      }
      title {
        english
        romaji
      }
    }
  }
}
''';
}
