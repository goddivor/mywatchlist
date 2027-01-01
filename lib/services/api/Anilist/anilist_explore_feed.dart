import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:mywatchlist/services/api/Anilist/anilist_discover_service.dart';
import 'package:mywatchlist/services/api/Anilist/anilist_feeds_service.dart';
import 'package:mywatchlist/services/api/Anilist/anilist_media.dart';
import 'package:mywatchlist/user/preferences/preferences.dart';

/// The aliases of [loadAnilistExplore]: one strip of the AniList Explore tab each.
abstract final class AnilistExploreStrips {
  static const String trending = 'trending';
  static const String airing = 'airing';
  static const String season = 'season';
  static const String nextSeason = 'nextSeason';
  static const String publishing = 'publishing';
  static const String top = 'top';
  static const String popular = 'popular';
  static const String upcoming = 'upcoming';
  static const String manhwa = 'manhwa';
  static const String reviews = 'reviews';
  static const String recommendations = 'recommendations';
  static const String topCharacters = 'topCharacters';
  static const String topStaff = 'topStaff';
}

/// The aliases of [loadAnilistSearchBrowse]: the search screen before anything is typed.
abstract final class AnilistSearchBrowseRows {
  static const String tagsAnime = 'tagsAnime';
  static const String tagsManga = 'tagsManga';
  static const String birthdayCharacters = 'birthdayCharacters';
  static const String birthdayStaff = 'birthdayStaff';
  static const String topCharacters = 'topCharacters';
  static const String topStaff = 'topStaff';
  static const String topStudios = 'topStudios';
}

String _titleLang() {
  try {
    return Preferences.general.preferredTitle.name;
  } catch (_) {
    return 'ro';
  }
}

/// The queries behind the media strips of the Explore tab of [category] at [now] (also what
/// each strip's "view all" opens).
Map<String, AnilistMediaQuery> anilistExploreQueries(String category, DateTime now) {
  final (season, year) = AnilistDiscoverService.seasonOf(now);
  final (next, nextYear) = AnilistFeedsService.nextSeason(season, year);
  final c = category == 'manga' ? 'manga' : 'anime';
  return {
    AnilistExploreStrips.trending: AnilistMediaQuery(category: c, sort: 'TRENDING_DESC'),
    if (c == 'anime') ...{
      AnilistExploreStrips.season:
          AnilistMediaQuery(category: c, sort: 'POPULARITY_DESC', season: season, seasonYear: year),
      AnilistExploreStrips.nextSeason:
          AnilistMediaQuery(category: c, sort: 'POPULARITY_DESC', season: next, seasonYear: nextYear),
    } else
      AnilistExploreStrips.publishing: AnilistMediaQuery(category: c, sort: 'POPULARITY_DESC', status: 'RELEASING'),
    AnilistExploreStrips.top: AnilistMediaQuery(category: c, sort: 'SCORE_DESC'),
    AnilistExploreStrips.popular: AnilistMediaQuery(category: c, sort: 'POPULARITY_DESC'),
    AnilistExploreStrips.upcoming: AnilistMediaQuery(category: c, sort: 'POPULARITY_DESC', status: 'NOT_YET_RELEASED'),
    if (c == 'manga')
      AnilistExploreStrips.manhwa: const AnilistMediaQuery(category: 'manga', sort: 'POPULARITY_DESC', country: 'KR'),
  };
}

/// Every strip of the Explore tab of [category] in ONE request (kept ten minutes by
/// [service]): the media strips of [anilistExploreQueries], what airs in the next 24 hours
/// (anime), the latest reviews and recommendations, the most loved characters and staff.
Future<AnilistFeed> loadAnilistExplore(
  AnilistFeedsService service,
  String category, {
  bool force = false,
  int count = 15,
  DateTime? now,
  String? titleLang,
}) async {
  final adult = await service.discover.adultAllowed();
  final at = now ?? DateTime.now();
  final manga = category == 'manga';
  final queries = anilistExploreQueries(category, at);
  final parts = <String, String>{
    for (final e in queries.entries) e.key: AnilistFeedsService.mediaPart(e.value, count, adult: adult),
    if (!manga)
      AnilistExploreStrips.airing: AnilistFeedsService.airingPart(at, at.add(const Duration(hours: 24))),
    AnilistExploreStrips.reviews: AnilistFeedsService.reviewsPart(manga ? 'MANGA' : 'ANIME', perPage: 10),
    AnilistExploreStrips.recommendations: AnilistFeedsService.recommendationsPart(perPage: 15),
    AnilistExploreStrips.topCharacters: AnilistFeedsService.peoplePart(staff: false),
    AnilistExploreStrips.topStaff: AnilistFeedsService.peoplePart(staff: true),
  };
  final (season, year) = AnilistDiscoverService.seasonOf(at);
  final key = ['alx-explore', category, adult, titleLang ?? _titleLang(), count, '$year$season'].join('|');
  return service.load(key, parts, force: force);
}

/// What the search screen shows before a search, in ONE request kept two hours: the tags of
/// the trending anime and manga, today's birthdays, the most loved characters and staff and
/// the most loved studios.
Future<AnilistFeed> loadAnilistSearchBrowse(AnilistFeedsService service, {bool force = false, String? titleLang}) async {
  final adult = await service.discover.adultAllowed();
  String tags(String type) => 'Page(perPage: 50) { media(type: $type, sort: [TRENDING_DESC]'
      '${adult ? '' : ', isAdult: false'}) { id tags { name rank isMediaSpoiler isAdult } } }';
  final parts = <String, String>{
    AnilistSearchBrowseRows.tagsAnime: tags('ANIME'),
    AnilistSearchBrowseRows.tagsManga: tags('MANGA'),
    AnilistSearchBrowseRows.birthdayCharacters: AnilistFeedsService.peoplePart(staff: false, birthday: true),
    AnilistSearchBrowseRows.birthdayStaff: AnilistFeedsService.peoplePart(staff: true, birthday: true),
    AnilistSearchBrowseRows.topCharacters: AnilistFeedsService.peoplePart(staff: false),
    AnilistSearchBrowseRows.topStaff: AnilistFeedsService.peoplePart(staff: true),
    AnilistSearchBrowseRows.topStudios: 'Page(perPage: 20) { studios(sort: [FAVOURITES_DESC]) { id name favourites '
        'media(perPage: 1, sort: [POPULARITY_DESC], isMain: true) { nodes { title { userPreferred } } } } }',
  };
  final key = ['alx-search-browse', adult, titleLang ?? _titleLang()].join('|');
  return service.load(key, parts, maxAge: const Duration(hours: 2), force: force);
}

/// The tags the titles of [alias] use most (rank 60 % and more, no spoiler tag, adult tags
/// only when [adult]), most used first, at most [max]. Null when the alias failed.
List<String>? anilistTopTags(AnilistFeed feed, String alias, {int max = 24, int minRank = 60}) {
  final page = feed.batch[alias];
  if (page == null) return null;
  return anilistCountTags(page['media'], adult: feed.adult, max: max, minRank: minRank);
}

@visibleForTesting
List<String> anilistCountTags(Object? media, {required bool adult, int max = 24, int minRank = 60}) {
  final counts = <String, int>{};
  if (media is List) {
    for (final m in media) {
      final tags = m is Map ? m['tags'] : null;
      if (tags is! List) continue;
      for (final t in tags) {
        if (t is! Map) continue;
        final name = t['name'];
        final rank = t['rank'];
        if (name is! String || name.isEmpty) continue;
        if (t['isMediaSpoiler'] == true || (!adult && t['isAdult'] == true)) continue;
        if (rank is num && rank < minRank) continue;
        counts[name] = (counts[name] ?? 0) + 1;
      }
    }
  }
  final names = counts.keys.toList()
    ..sort((a, b) {
      final c = counts[b]!.compareTo(counts[a]!);
      return c != 0 ? c : a.compareTo(b);
    });
  return names.take(max).toList();
}

/// The studios of [alias] as search hits. Null when the alias failed.
List<AnilistSearchHit>? anilistStudioHits(AnilistFeed feed, String alias) {
  final page = feed.batch[alias];
  if (page == null) return null;
  final rows = page['studios'];
  return [
    if (rows is List)
      for (final r in rows)
        if (r is Map<String, dynamic>)
          if (AnilistSearchHit.fromJson(AnilistSearchKind.studios, r) case final hit?) hit,
  ];
}

/// A random AniList title of [category]: one page of 50 among the 2 000 most popular, one
/// title of it. One request.
Future<AnilistMedia?> anilistRandomTitle(AnilistDiscoverService service, String category, {math.Random? random}) async {
  final r = random ?? math.Random();
  final page = await service.media(
    AnilistMediaQuery(category: category, sort: 'POPULARITY_DESC'),
    page: 1 + r.nextInt(40),
    perPage: 50,
  );
  if (page.items.isEmpty) return null;
  return page.items[r.nextInt(page.items.length)];
}
