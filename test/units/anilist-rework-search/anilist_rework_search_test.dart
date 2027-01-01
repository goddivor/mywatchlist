import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mywatchlist/generated/l10n.dart';
import 'package:mywatchlist/pages/Anilist/anilist_explore_page.dart';
import 'package:mywatchlist/services/api/Anilist/anilist_catalog.dart';
import 'package:mywatchlist/services/api/Anilist/anilist_discover_service.dart';
import 'package:mywatchlist/services/api/Anilist/anilist_explore_feed.dart';
import 'package:mywatchlist/services/api/Anilist/anilist_feeds_service.dart';
import 'package:mywatchlist/services/api/Anilist/anilist_graphql.dart';
import 'package:mywatchlist/services/api/Anilist/anilist_media.dart';
import 'package:mywatchlist/user/accounts/account_bloc.dart';
import 'package:mywatchlist/user/MAL/mal_home_preferences_bloc.dart';
import 'package:mywatchlist/user/preferences/preferences.dart';
import 'package:mywatchlist/widgets/Anilist/search/anilist_search_history.dart';
import 'package:mywatchlist/widgets/Anilist/search/anilist_search_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/no_network.dart';

// Every request goes to a fake AniList; shapes follow AniList's public answers.

Map<String, dynamic> _media(int id, {String type = 'ANIME', String? banner, String format = 'TV'}) => {
      'id': id,
      'type': type,
      'format': format,
      'status': 'RELEASING',
      'episodes': 12,
      'weightedScore': 80,
      'popularity': 1000,
      'isAdult': false,
      'title': {'romaji': 'Title $id'},
      'coverImage': {'large': 'https://img/$id.jpg'},
      'bannerImage': banner,
    };

Map<String, dynamic> _page(String field, List<Object> rows, {bool next = false}) => {
      'pageInfo': {'hasNextPage': next},
      field: rows,
    };

/// A fake AniList: [answer] gets the query and returns the `data` object.
AnilistGraphql _fake(List<String> log, Map<String, dynamic> Function(String query) answer) =>
    AnilistGraphql(sender: (body, {required auth}) async {
      final query = (jsonDecode(body) as Map<String, dynamic>)['query'] as String;
      log.add(query);
      return http.Response.bytes(utf8.encode(jsonEncode({'data': answer(query)})), 200,
          headers: {'content-type': 'application/json; charset=utf-8'});
    });

/// The alias names of a batch request.
Set<String> _aliases(String query) =>
    RegExp(r'^\s+([A-Za-z_][A-Za-z0-9_]*): ', multiLine: true).allMatches(query).map((m) => m.group(1)!).toSet();

const _catalogAnswer = {
  'genres': ['Action', 'Drama', 'Hentai'],
  'tags': [
    {'id': 1, 'name': 'Isekai', 'category': 'Theme-Fantasy'},
  ],
  'anime': <Object>[],
  'manga': <Object>[],
};

void main() {
  setUpAll(() async {
    forbidNetwork();
    await S.load(const Locale('en'));
  });

  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('category pictures', () {
    test('one alias per genre and format of both categories, Hentai only when adult', () {
      final (parts, keys) = AnilistCategoryPictures.requestParts(['Action', 'Drama'], adult: false);
      // 2 genres + 7 anime formats, 2 genres + 3 manga formats.
      expect(parts.length, 14);
      expect(keys['c0'], 'anime|genre|Action');
      expect(keys.values, contains('manga|format|ONE_SHOT'));
      expect(parts['c0'], contains('genre: "Action"'));
      expect(parts['c0'], contains('isAdult: false'));
      final (adultParts, _) = AnilistCategoryPictures.requestParts(['Hentai'], adult: true);
      expect(adultParts['c0'], isNot(contains('isAdult')));
    });

    test('a card skips a title an earlier card shows and prefers a banner', () {
      final keys = {'c0': 'anime|genre|Action', 'c1': 'anime|genre|Drama', 'c2': 'manga|genre|Action'};
      Map<String, dynamic> page(List<Map<String, dynamic>> media) => {'media': media};
      final urls = AnilistCategoryPictures.pick({
        'c0': page([_media(1, banner: 'https://b/1'), _media(2, banner: 'https://b/2')]),
        // Title 1 is taken by Action; title 3 has no banner, title 4 has one.
        'c1': page([_media(1, banner: 'https://b/1'), _media(3), _media(4, banner: 'https://b/4')]),
        // Another category may show the same title again.
        'c2': page([_media(1, banner: 'https://b/1')]),
      }, keys);
      expect(urls, {
        'anime|genre|Action': 'https://b/1',
        'anime|genre|Drama': 'https://b/4',
        'manga|genre|Action': 'https://b/1',
      });
    });

    test('read once, kept a day on the device', () async {
      final log = <String>[];
      var now = DateTime(2027, 1, 1, 10);
      final gql = _fake(log, (q) {
        if (q.contains('GenreCollection')) return _catalogAnswer;
        return {
          for (final a in _aliases(q))
            a: {
              'media': [_media(a.hashCode % 1000, banner: 'https://b/$a')]
            },
        };
      });
      AnilistCategoryPictures make() => AnilistCategoryPictures(
            client: gql,
            catalog: AnilistCatalog(client: gql, clock: () => now),
            clock: () => now,
          );
      final first = await make().load(adult: false);
      expect(first, isNotNull);
      expect(first!.genre('anime', 'Action'), startsWith('https://b/'));
      // Hentai is not asked without adult content.
      expect(first.genre('anime', 'Hentai'), isNull);
      final pictureRequests = log.where((q) => q.contains('bannerImage')).length;
      expect(pictureRequests, 1);

      // A new instance (the app restarted) reads the device copy.
      now = now.add(const Duration(hours: 5));
      final again = await make().load(adult: false);
      expect(again!.urls, first.urls);
      expect(log.where((q) => q.contains('bannerImage')).length, 1);

      // A day later it asks again.
      now = now.add(const Duration(days: 1));
      await make().load(adult: false);
      expect(log.where((q) => q.contains('bannerImage')).length, 2);
    });
  });

  group('search browse rows', () {
    test('the most used tags of the trending titles, without spoilers or weak tags', () {
      Map<String, dynamic> t(String name, int rank, {bool spoiler = false, bool adult = false}) =>
          {'name': name, 'rank': rank, 'isMediaSpoiler': spoiler, 'isAdult': adult};
      final tags = anilistCountTags([
        {
          'tags': [t('Isekai', 90), t('Magic', 80), t('Twist', 95, spoiler: true), t('Nudity', 70, adult: true)]
        },
        {
          'tags': [t('Magic', 75), t('School', 40)]
        },
        {
          'tags': [t('Magic', 61), t('Isekai', 60)]
        },
      ], adult: false);
      expect(tags, ['Magic', 'Isekai']);
    });

    test('the search history keeps the newest first, without doubles', () async {
      final history = AnilistSearchHistory();
      await history.addQuery('frieren');
      await history.addQuery('Bocchi');
      await history.addQuery('FRIEREN');
      expect(history.queries.value, ['FRIEREN', 'Bocchi']);
      await history.addRecent(const AnilistMedia(id: 1, category: 'anime', title: 'A', coverUrl: 'c', score: 8.1));
      await history.addRecent(const AnilistMedia(id: 2, category: 'manga', title: 'B'));
      await history.addRecent(const AnilistMedia(id: 1, category: 'anime', title: 'A'));
      expect(history.recent.value.map((m) => m.id), [1, 2]);

      final reread = AnilistSearchHistory();
      await reread.load();
      expect(reread.queries.value, ['FRIEREN', 'Bocchi']);
      expect(reread.recent.value.map((m) => m.category), ['anime', 'manga']);
    });
  });

  group('explore feed', () {
    AnilistFeedsService service(AnilistGraphql gql) => AnilistFeedsService(
          client: gql,
          discover: AnilistDiscoverService(client: gql, signedIn: () => false, appAdult: () => false),
          signedIn: () => false,
          titleLang: () => 'ro',
        );

    test('every strip of a category in one request, kept ten minutes', () async {
      final log = <String>[];
      final feeds = service(_fake(log, (q) => {for (final a in _aliases(q)) a: _page('media', [_media(1)])}));
      final now = DateTime(2027, 1, 1);
      await loadAnilistExplore(feeds, 'anime', now: now, titleLang: 'ro');
      await loadAnilistExplore(feeds, 'anime', now: now, titleLang: 'ro');
      expect(log, hasLength(1));
      expect(_aliases(log.single), {
        AnilistExploreStrips.trending,
        AnilistExploreStrips.season,
        AnilistExploreStrips.nextSeason,
        AnilistExploreStrips.top,
        AnilistExploreStrips.popular,
        AnilistExploreStrips.upcoming,
        AnilistExploreStrips.airing,
        AnilistExploreStrips.reviews,
        AnilistExploreStrips.recommendations,
        AnilistExploreStrips.topCharacters,
        AnilistExploreStrips.topStaff,
      });
      expect(log.single, contains('status_in: [NOT_YET_RELEASED]'));

      await loadAnilistExplore(feeds, 'manga', now: now, titleLang: 'ro');
      final manga = _aliases(log.last);
      expect(manga, containsAll([AnilistExploreStrips.publishing, AnilistExploreStrips.manhwa]));
      expect(manga, isNot(contains(AnilistExploreStrips.airing)));
      expect(manga, isNot(contains(AnilistExploreStrips.season)));
    });
  });

  group('screens', () {
    late List<String> log;
    late AnilistGraphql gql;
    late AnilistFeedsService feeds;
    late AnilistDiscoverService discover;

    Map<String, dynamic> answer(String q) {
      if (q.contains('GenreCollection')) return _catalogAnswer;
      if (q.contains('bannerImage coverImage { large } } }') && q.contains('c0:')) {
        return {
          for (final a in _aliases(q))
            a: {
              'media': [_media(int.parse(a.substring(1)) + 500, banner: 'https://b/$a')]
            },
        };
      }
      if (q.contains('tagsAnime:')) {
        return {
          AnilistSearchBrowseRows.tagsAnime: {
            'media': [
              {
                'id': 1,
                'tags': [
                  {'name': 'Isekai', 'rank': 90}
                ]
              },
            ],
          },
          AnilistSearchBrowseRows.tagsManga: {'media': <Object>[]},
          AnilistSearchBrowseRows.birthdayCharacters: {'characters': <Object>[]},
          AnilistSearchBrowseRows.birthdayStaff: {'staff': <Object>[]},
          AnilistSearchBrowseRows.topCharacters: {
            'characters': [
              {
                'id': 40,
                'name': {'userPreferred': 'Loved Character'},
                'favourites': 5000,
              },
            ],
          },
          AnilistSearchBrowseRows.topStaff: {'staff': <Object>[]},
          AnilistSearchBrowseRows.topStudios: {'studios': <Object>[]},
        };
      }
      if (q.contains('trending:') && q.contains('topStaff:')) {
        return {
          for (final a in _aliases(q))
            a: switch (a) {
              AnilistExploreStrips.airing => {'airingSchedules': <Object>[]},
              AnilistExploreStrips.reviews => {'reviews': <Object>[]},
              AnilistExploreStrips.recommendations => {'recommendations': <Object>[]},
              AnilistExploreStrips.topCharacters => {'characters': <Object>[]},
              AnilistExploreStrips.topStaff => {'staff': <Object>[]},
              _ => _page('media', [_media(a == AnilistExploreStrips.trending ? 11 : 20 + a.length)]),
            },
        };
      }
      if (q.contains('characters(search')) {
        return {
          'Page': _page('characters', [
            {
              'id': 7,
              'name': {'userPreferred': 'Frieren'},
              'favourites': 10,
            },
          ]),
        };
      }
      if (q.contains('media(')) {
        return {
          'Page': _page('media', [_media(1), _media(2)])
        };
      }
      return {};
    }

    setUp(() {
      log = [];
      gql = _fake(log, answer);
      discover = AnilistDiscoverService(client: gql, signedIn: () => false, appAdult: () => false, titleLang: () => 'ro');
      feeds = AnilistFeedsService(client: gql, discover: discover, signedIn: () => false, titleLang: () => 'ro');
    });

    Future<void> pump(WidgetTester tester, Widget page) async {
      final prefs = PreferencesBloc(store: PreferencesStore(await SharedPreferences.getInstance()));
      addTearDown(prefs.close);
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MultiBlocProvider(
        providers: [
          BlocProvider(create: (_) => AccountBloc()),
          BlocProvider(create: (_) => HomePreferencesBloc()),
          BlocProvider.value(value: prefs),
        ],
        child: MaterialApp(
          localizationsDelegates: const [
            S.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: S.delegate.supportedLocales,
          home: page,
        ),
      ));
      await tester.pumpAndSettle();
    }

    int searches() => log.where((q) => q.contains(r'Page(page: $page')).length;

    testWidgets('search: browse rows, autocomplete, results, kinds and history', (tester) async {
      final history = AnilistSearchHistory();
      await pump(
        tester,
        AnilistSearchView(
          service: discover,
          feeds: feeds,
          catalog: AnilistCatalog(client: gql),
          history: history,
        ),
      );
      // The six kinds, then the browse rows: genres, popular tags, the most loved characters.
      for (final k in AnilistSearchKind.values) {
        expect(find.byKey(ValueKey('alx-search-pill-${k.name}')), findsOneWidget);
      }
      expect(find.text('Popular tags'), findsOneWidget);
      expect(find.byKey(const ValueKey('alx-home-tag-Isekai')), findsOneWidget);
      expect(find.byKey(const ValueKey('alx-home-genre-Action')), findsOneWidget);
      // Hentai is an adult genre.
      expect(find.byKey(const ValueKey('alx-home-genre-Hentai')), findsNothing);
      expect(find.text('Loved Character'), findsOneWidget);
      final browseRequests = log.where((q) => q.contains('tagsAnime:')).length;
      expect(browseRequests, 1);

      // Typing: the autocomplete after a short pause.
      await tester.enterText(find.byKey(const ValueKey('alx-search-field')), 'title');
      await tester.pump(const Duration(milliseconds: 100));
      expect(searches(), 0);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('alx-suggestion-1')), findsOneWidget);

      // Submitting: the results as the cards of the list; the text goes to the history.
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('alx-result-1')), findsOneWidget);
      expect(find.byKey(const ValueKey('alx-result-2')), findsOneWidget);
      expect(history.queries.value, ['title']);

      // Characters: the same text over characters, no filter button.
      await tester.tap(find.byKey(const ValueKey('alx-search-pill-characters')));
      await tester.pumpAndSettle();
      expect(find.text('Frieren'), findsOneWidget);
      expect(find.byKey(const ValueKey('alx-search-filters')), findsNothing);

      // Clearing goes back to the browse rows without asking them again.
      await tester.tap(find.byKey(const ValueKey('alx-search-clear')));
      await tester.pumpAndSettle();
      expect(find.text('Recent searches'), findsOneWidget);
      expect(log.where((q) => q.contains('tagsAnime:')).length, browseRequests);
    });

    testWidgets('search: a browse query with a filter runs at opening, the chip removes it', (tester) async {
      await pump(
        tester,
        AnilistSearchView(
          query: const AnilistMediaQuery(category: 'anime', sort: 'SEARCH_MATCH', genre: 'Drama'),
          service: discover,
          feeds: feeds,
          catalog: AnilistCatalog(client: gql),
          history: AnilistSearchHistory(),
        ),
      );
      expect(find.byKey(const ValueKey('alx-result-1')), findsOneWidget);
      expect(searches(), 1);
      expect(find.widgetWithText(InputChip, 'Drama'), findsOneWidget);
      await tester.tap(find.descendant(of: find.widgetWithText(InputChip, 'Drama'), matching: find.byType(Icon)));
      await tester.pumpAndSettle();
      // Without a text or filter: back to the browse rows, nothing searched.
      expect(find.widgetWithText(InputChip, 'Drama'), findsNothing);
      expect(searches(), 1);
      expect(find.text('Popular tags'), findsOneWidget);
    });

    testWidgets('search: the filter sheet is MyAnimeList\'s and applies the genres picked', (tester) async {
      await pump(
        tester,
        AnilistSearchView(
          service: discover,
          feeds: feeds,
          catalog: AnilistCatalog(client: gql),
          history: AnilistSearchHistory(),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('alx-search-filters')));
      await tester.pumpAndSettle();
      expect(find.text('Search filters'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('alx-filter-row-genres')));
      await tester.pumpAndSettle();
      // Tap once: included; twice: excluded.
      await tester.tap(find.byKey(const ValueKey('alx-genre-pill-Action')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('alx-genre-pill-Drama')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('alx-genre-pill-Drama')));
      await tester.pumpAndSettle();
      expect(find.text('Apply (2)'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('alx-filter-apply')));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(InputChip, 'Action'), findsOneWidget);
      expect(find.widgetWithText(InputChip, 'Not Drama'), findsOneWidget);
      expect(find.byKey(const ValueKey('alx-result-1')), findsOneWidget);
    });

    testWidgets('explore: strips, picture cards and the community from three requests', (tester) async {
      // One catalog, as in the app (the pictures read its genres).
      final catalog = AnilistCatalog(client: gql);
      await pump(
        tester,
        AnilistExplorePage(
          service: feeds,
          catalog: catalog,
          pictures: AnilistCategoryPictures(client: gql, catalog: catalog),
          embedded: true,
          now: () => DateTime(2027, 1, 1),
        ),
      );
      expect(find.text('Trending now'), findsOneWidget);
      expect(find.text('Title 11'), findsOneWidget);
      // One explore request.
      expect(log.where((q) => q.contains('topStaff:') && q.contains('trending:')).length, 1);

      final scrollable = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(find.text('Top Upcoming Anime'), 300, scrollable: scrollable);
      await tester.scrollUntilVisible(find.byKey(const ValueKey('alx-genre-Action')), 300,
          scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('alx-genre-Action')), findsOneWidget);
      // One picture request for every genre and format card.
      expect(log.where((q) => q.contains('c0:')).length, 1);
      await tester.scrollUntilVisible(find.byKey(const ValueKey('alx-community-forum')), 300,
          scrollable: find.byType(Scrollable).first);
      expect(find.byKey(const ValueKey('alx-community-reviews')), findsOneWidget);
      expect(find.byKey(const ValueKey('alx-explore-tags')), findsOneWidget);

      // Manga: its own strips in one more request; the pictures are not asked again.
      await tester.fling(find.byType(Scrollable).first, const Offset(0, 20000), 20000);
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: find.byKey(const ValueKey('alx-explore-toggle')), matching: find.text('Manga')));
      await tester.pumpAndSettle();
      expect(log.where((q) => q.contains('manhwa:')).length, 1);
      expect(find.text('Publishing now'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Top upcoming manga'), 300, scrollable: find.byType(Scrollable).first);
      expect(log.where((q) => q.contains('c0:')).length, 1);
    });
  });
}
