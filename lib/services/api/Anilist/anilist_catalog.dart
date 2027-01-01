import 'dart:convert';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:mywatchlist/services/api/Anilist/anilist_discover_service.dart';
import 'package:mywatchlist/services/api/Anilist/anilist_graphql.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A tag of AniList (`MediaTagCollection`).
@immutable
class AnilistTag {
  final int id;
  final String name;
  final String? description;

  /// AniList's category, e.g. `Theme-Fantasy`, `Setting-Scene`, `Cast-Traits`.
  final String category;
  final bool isGeneralSpoiler;
  final bool isAdult;

  const AnilistTag({
    required this.id,
    required this.name,
    this.description,
    required this.category,
    this.isGeneralSpoiler = false,
    this.isAdult = false,
  });

  static AnilistTag? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final name = json['name'];
    if (id is! num || name is! String || name.isEmpty) return null;
    final description = json['description'];
    final category = json['category'];
    return AnilistTag(
      id: id.toInt(),
      name: name,
      description: description is String && description.trim().isNotEmpty ? description.trim() : null,
      category: category is String && category.isNotEmpty ? category : 'Other',
      isGeneralSpoiler: json['isGeneralSpoiler'] == true,
      isAdult: json['isAdult'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'description': description,
        'category': category,
        'isGeneralSpoiler': isGeneralSpoiler,
        'isAdult': isAdult,
      };
}

/// A streaming (anime) or reading (manga) service AniList links titles to
/// (`ExternalLinkSourceCollection(type: STREAMING)`), the values of `licensedById_in`.
@immutable
class AnilistLinkSource {
  final int id;
  final String site;

  /// The language of the service when AniList lists one site per language (`Korean`…).
  final String? language;
  final String? iconUrl;

  const AnilistLinkSource({required this.id, required this.site, this.language, this.iconUrl});

  /// The site, with its language when it has one: AniList lists some sites once per language.
  String get label => language == null ? site : '$site ($language)';

  static AnilistLinkSource? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final site = json['site'];
    if (id is! num || site is! String || site.isEmpty) return null;
    final language = json['language'];
    final icon = json['icon'];
    return AnilistLinkSource(
      id: id.toInt(),
      site: site,
      language: language is String && language.isNotEmpty ? language : null,
      iconUrl: icon is String && icon.isNotEmpty ? icon : null,
    );
  }

  Map<String, dynamic> toJson() => {'id': id, 'site': site, 'language': language, 'icon': iconUrl};
}

/// AniList's genres, tags and streaming / reading services, as of [fetchedAt].
@immutable
class AnilistCatalogData {
  final List<String> genres;
  final List<AnilistTag> tags;
  final List<AnilistLinkSource> animeSources;
  final List<AnilistLinkSource> mangaSources;
  final DateTime fetchedAt;

  /// True for the built-in genre list used before AniList ever answered (no tags, no services).
  final bool isFallback;

  const AnilistCatalogData({
    required this.genres,
    required this.tags,
    required this.animeSources,
    required this.mangaSources,
    required this.fetchedAt,
    this.isFallback = false,
  });

  /// What the app shows when AniList has never answered.
  factory AnilistCatalogData.fallback() => AnilistCatalogData(
        genres: AnilistDiscoverService.genres,
        tags: const [],
        animeSources: const [],
        mangaSources: const [],
        fetchedAt: DateTime.fromMillisecondsSinceEpoch(0),
        isFallback: true,
      );

  /// The genres to offer: `Hentai` (an adult genre) only when [adult] is allowed.
  List<String> genresFor({required bool adult}) =>
      [for (final g in genres) if (adult || g != 'Hentai') g];

  /// The tags to offer: adult tags only when [adult] is allowed.
  List<AnilistTag> tagsFor({required bool adult}) =>
      [for (final t in tags) if (adult || !t.isAdult) t];

  /// The categories of [tags], in AniList's order of first appearance sorted by name.
  List<String> categoriesFor({required bool adult}) {
    final set = <String>{for (final t in tagsFor(adult: adult)) t.category};
    return set.toList()..sort();
  }

  List<AnilistLinkSource> sourcesFor(String category) =>
      category == 'manga' ? mangaSources : animeSources;

  AnilistTag? tagNamed(String name) {
    for (final t in tags) {
      if (t.name == name) return t;
    }
    return null;
  }

  AnilistLinkSource? sourceWithId(int id) {
    for (final s in [...animeSources, ...mangaSources]) {
      if (s.id == id) return s;
    }
    return null;
  }

  /// Reads AniList's answer (aliases `genres`, `tags`, `anime`, `manga`).
  factory AnilistCatalogData.fromAnswer(Map<String, dynamic> data, DateTime at) {
    List<AnilistLinkSource> sources(Object? list) {
      final seen = <int>{};
      return [
        if (list is List)
          for (final s in list)
            if (AnilistLinkSource.fromJson(s) case final source? when seen.add(source.id)) source,
      ]..sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));
    }

    final genres = data['genres'];
    final tags = data['tags'];
    return AnilistCatalogData(
      genres: [
        if (genres is List)
          for (final g in genres)
            if (g is String && g.isNotEmpty) g,
      ],
      tags: [
        if (tags is List)
          for (final t in tags)
            if (AnilistTag.fromJson(t) case final tag?) tag,
      ],
      animeSources: sources(data['anime']),
      mangaSources: sources(data['manga']),
      fetchedAt: at,
    );
  }

  Map<String, dynamic> toJson() => {
        'at': fetchedAt.millisecondsSinceEpoch,
        'genres': genres,
        'tags': [for (final t in tags) t.toJson()],
        'anime': [for (final s in animeSources) s.toJson()],
        'manga': [for (final s in mangaSources) s.toJson()],
      };

  static AnilistCatalogData? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final at = json['at'];
    if (at is! num) return null;
    final data = AnilistCatalogData.fromAnswer(json, DateTime.fromMillisecondsSinceEpoch(at.toInt()));
    return data.genres.isEmpty ? null : data;
  }
}

/// Loads [AnilistCatalogData] in one request (four aliases, one rate-limit token) and keeps it
/// a day, in memory and on the device. A failed refresh keeps serving the last copy; with no
/// copy at all, the built-in genres ([AnilistCatalogData.fallback]).
class AnilistCatalog {
  AnilistCatalog({
    AnilistGraphql? client,
    Future<SharedPreferences> Function()? prefs,
    DateTime Function()? clock,
  })  : _client = client,
        _prefs = prefs ?? SharedPreferences.getInstance,
        _clock = clock ?? DateTime.now;

  static AnilistCatalog instance = AnilistCatalog();

  static const Duration maxAge = Duration(days: 1);
  static const String storageKey = 'anilist_catalog_v1';

  final AnilistGraphql? _client;
  final Future<SharedPreferences> Function() _prefs;
  final DateTime Function() _clock;

  AnilistGraphql get _gql => _client ?? AnilistGraphql.instance;

  AnilistCatalogData? _data;
  Future<AnilistCatalogData>? _loading;

  /// The last loaded catalog, null before the first [load] ends.
  AnilistCatalogData? get cached => _data;

  bool _fresh(AnilistCatalogData d) => !d.isFallback && _clock().difference(d.fetchedAt) < maxAge;

  /// The catalog: the kept copy while it is less than a day old, else AniList's. Never throws.
  Future<AnilistCatalogData> load({bool force = false}) {
    final kept = _data;
    if (!force && kept != null && _fresh(kept)) return Future.value(kept);
    return _loading ??= _load(force).whenComplete(() => _loading = null);
  }

  Future<AnilistCatalogData> _load(bool force) async {
    final stored = _data ?? await _readDisk();
    if (stored != null) _data = stored;
    if (!force && stored != null && _fresh(stored)) return stored;
    try {
      final batch = await _gql.batch(const {
        'genres': 'GenreCollection',
        'tags': 'MediaTagCollection { id name description category isGeneralSpoiler isAdult }',
        'anime': 'ExternalLinkSourceCollection(type: STREAMING, mediaType: ANIME) { id site icon language }',
        'manga': 'ExternalLinkSourceCollection(type: STREAMING, mediaType: MANGA) { id site icon language }',
      });
      final fetched = AnilistCatalogData.fromAnswer(batch.data, _clock());
      if (fetched.genres.isEmpty) throw const AnilistError(200, 'No genres');
      _data = fetched;
      await _writeDisk(fetched);
      return fetched;
    } catch (_) {
      return _data ??= AnilistCatalogData.fallback();
    }
  }

  Future<AnilistCatalogData?> _readDisk() async {
    try {
      final raw = (await _prefs()).getString(storageKey);
      if (raw == null) return null;
      // About 120 KB of JSON: decoded off the UI isolate.
      return await Isolate.run(() => AnilistCatalogData.fromJson(json.decode(raw)));
    } catch (_) {
      return null;
    }
  }

  Future<void> _writeDisk(AnilistCatalogData data) async {
    try {
      await (await _prefs()).setString(storageKey, json.encode(data.toJson()));
    } catch (_) {
      // A cache that cannot be written only costs a request next time.
    }
  }
}

/// The picture of every genre and format card of the AniList Explore tab, as of [fetchedAt]:
/// for each card, the banner (else the cover) of its most popular title that no earlier card
/// of the same category already shows. Keys: [keyOf].
@immutable
class AnilistCategoryPicturesData {
  final Map<String, String> urls;
  final DateTime fetchedAt;

  /// Adult titles were allowed when it was read (the `Hentai` card has a picture).
  final bool adult;

  const AnilistCategoryPicturesData({required this.urls, required this.fetchedAt, this.adult = false});

  /// The key of the card [value] (a genre name or a `MediaFormat`) of [kind] (`genre` |
  /// `format`) in [category] (`anime` | `manga`).
  static String keyOf(String category, String kind, String value) => '$category|$kind|$value';

  String? genre(String category, String genre) => urls[keyOf(category, 'genre', genre)];
  String? format(String category, String format) => urls[keyOf(category, 'format', format)];

  Map<String, dynamic> toJson() => {'at': fetchedAt.millisecondsSinceEpoch, 'adult': adult, 'urls': urls};

  static AnilistCategoryPicturesData? fromJson(Object? json) {
    if (json is! Map) return null;
    final at = json['at'];
    final urls = json['urls'];
    if (at is! num || urls is! Map) return null;
    return AnilistCategoryPicturesData(
      urls: {
        for (final e in urls.entries)
          if (e.key is String && e.value is String) e.key as String: e.value as String,
      },
      fetchedAt: DateTime.fromMillisecondsSinceEpoch(at.toInt()),
      adult: json['adult'] == true,
    );
  }
}

/// Loads [AnilistCategoryPicturesData] in ONE request (one alias per card, the first titles of
/// each genre and format by popularity, a few fields each) and keeps it a day, in memory and
/// on the device. AniList data only. Never throws: a failed read keeps the last copy, or no
/// pictures at all (the cards then keep their tonal look).
class AnilistCategoryPictures {
  AnilistCategoryPictures({
    AnilistGraphql? client,
    AnilistCatalog? catalog,
    Future<SharedPreferences> Function()? prefs,
    DateTime Function()? clock,
  })  : _client = client,
        _catalog = catalog,
        _prefs = prefs ?? SharedPreferences.getInstance,
        _clock = clock ?? DateTime.now;

  static AnilistCategoryPictures instance = AnilistCategoryPictures();

  static const Duration maxAge = Duration(days: 1);
  static const String storageKey = 'anilist_explore_pictures_v1';

  /// Titles read per card: enough to skip the ones an earlier card already shows.
  static const int perCard = 5;

  final AnilistGraphql? _client;
  final AnilistCatalog? _catalog;
  final Future<SharedPreferences> Function() _prefs;
  final DateTime Function() _clock;

  AnilistGraphql get _gql => _client ?? AnilistGraphql.instance;

  AnilistCategoryPicturesData? _data;
  Future<AnilistCategoryPicturesData?>? _loading;

  /// The last loaded pictures, null before the first [load] ends.
  AnilistCategoryPicturesData? get cached => _data;

  bool _fresh(AnilistCategoryPicturesData d, bool adult) =>
      d.adult == adult && _clock().difference(d.fetchedAt) < maxAge;

  /// The pictures: the kept copy while it is less than a day old (read with the same [adult]
  /// setting), else AniList's. Null when AniList never answered.
  Future<AnilistCategoryPicturesData?> load({required bool adult}) {
    final kept = _data;
    if (kept != null && _fresh(kept, adult)) return Future.value(kept);
    return _loading ??= _load(adult).whenComplete(() => _loading = null);
  }

  Future<AnilistCategoryPicturesData?> _load(bool adult) async {
    final stored = _data ?? await _readDisk();
    if (stored != null) _data = stored;
    if (stored != null && _fresh(stored, adult)) return stored;
    try {
      final catalog = await (_catalog ?? AnilistCatalog.instance).load();
      final (parts, keys) = requestParts(catalog.genresFor(adult: adult), adult: adult);
      final batch = await _gql.batch(parts);
      final urls = pick(batch.data, keys);
      if (urls.isEmpty) throw const AnilistError(200, 'No pictures');
      final fetched = AnilistCategoryPicturesData(urls: urls, fetchedAt: _clock(), adult: adult);
      _data = fetched;
      await _writeDisk(fetched);
      return fetched;
    } catch (_) {
      return _data;
    }
  }

  /// The aliases of the request and the card key of each alias, categories and cards in the
  /// order the Explore tab shows them (that order decides which card keeps a shared title).
  @visibleForTesting
  static (Map<String, String>, Map<String, String>) requestParts(List<String> genres, {required bool adult}) {
    final parts = <String, String>{};
    final keys = <String, String>{};
    void add(String category, String kind, String value, String filter) {
      final alias = 'c${parts.length}';
      final type = category == 'manga' ? 'MANGA' : 'ANIME';
      // Hentai is adult only: asking it with isAdult false would answer nothing.
      final adultArg = adult ? '' : ', isAdult: false';
      parts[alias] = 'Page(perPage: $perCard) { media(type: $type, $filter, sort: [POPULARITY_DESC]$adultArg) '
          '{ id bannerImage coverImage { large } } }';
      keys[alias] = AnilistCategoryPicturesData.keyOf(category, kind, value);
    }

    for (final category in const ['anime', 'manga']) {
      for (final g in genres) {
        add(category, 'genre', g, 'genre: ${json.encode(g)}');
      }
      for (final f in AnilistFilterValues.formatsFor(category)) {
        add(category, 'format', f, 'format: $f');
      }
    }
    return (parts, keys);
  }

  /// One picture per card of [data] (aliases of [keys], in order): the banner of the first
  /// title no earlier card of the same category shows, else its cover.
  @visibleForTesting
  static Map<String, String> pick(Map<String, dynamic> data, Map<String, String> keys) {
    String? text(Object? v) => v is String && v.isNotEmpty ? v : null;
    final used = <String, Set<int>>{};
    final out = <String, String>{};
    for (final e in keys.entries) {
      final page = data[e.key];
      final media = page is Map ? page['media'] : null;
      if (media is! List) continue;
      final category = e.value.split('|').first;
      final seen = used.putIfAbsent(category, () => <int>{});
      final items = [
        for (final m in media)
          if (m is Map && m['id'] is num)
            (
              id: (m['id'] as num).toInt(),
              banner: text(m['bannerImage']),
              cover: m['coverImage'] is Map ? text((m['coverImage'] as Map)['large']) : null,
            ),
      ].where((m) => m.banner != null || m.cover != null).toList();
      final fresh = items.where((m) => !seen.contains(m.id));
      final chosen = fresh.where((m) => m.banner != null).firstOrNull ?? fresh.firstOrNull ?? items.firstOrNull;
      if (chosen == null) continue;
      seen.add(chosen.id);
      out[e.value] = (chosen.banner ?? chosen.cover)!;
    }
    return out;
  }

  Future<AnilistCategoryPicturesData?> _readDisk() async {
    try {
      final raw = (await _prefs()).getString(storageKey);
      return raw == null ? null : AnilistCategoryPicturesData.fromJson(json.decode(raw));
    } catch (_) {
      return null;
    }
  }

  Future<void> _writeDisk(AnilistCategoryPicturesData data) async {
    try {
      await (await _prefs()).setString(storageKey, json.encode(data.toJson()));
    } catch (_) {}
  }
}
