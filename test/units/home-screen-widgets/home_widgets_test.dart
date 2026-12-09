import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywatchlist/generated/l10n.dart';
import 'package:mywatchlist/screens/MAL/detail/actions/detail_actions.dart';
import 'package:mywatchlist/screens/MAL/detail/detail_data.dart';
import 'package:mywatchlist/screens/settings/anime_manga_settings.dart';
import 'package:mywatchlist/services/api/MAL/mal_anime.dart';
import 'package:mywatchlist/services/home_widgets/home_widgets.dart';
import 'package:mywatchlist/services/notifications/notification_models.dart';
import 'package:mywatchlist/user/preferences/preferences.dart';
import 'package:mywatchlist/widgets/calendar/airing_schedule.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakePlatform implements HomeWidgetsPlatform {
  int widgets = 0;
  String pinResult = 'widget';
  bool calendarPinned = true;
  String? launch;
  int refreshed = 0;
  final pins = <String>[];
  void Function(String payload)? open;
  VoidCallback? stale;

  @override
  bool get isSupported => true;
  @override
  Future<int> count() async => widgets;
  @override
  Future<void> refresh() async => refreshed++;
  @override
  Future<String> pinAnime({required int malId, required String title, String? cover}) async {
    pins.add('$malId $title $cover');
    return pinResult;
  }

  @override
  Future<bool> pinCalendar() async {
    pins.add('calendar');
    return calendarPinned;
  }

  int missing = 0;
  @override
  Future<String?> takePayload() async {
    if (missing-- > 0) throw MissingPluginException();
    return launch;
  }
  @override
  void listen({required void Function(String payload) onOpen, required VoidCallback onStale}) {
    open = onOpen;
    stale = onStale;
  }
}

final now = DateTime.utc(2026, 12, 9, 9);

AiringCandidate candidate(int id, {String? image = 'https://cdn/x.jpg'}) =>
    AiringCandidate(malId: id, title: 'Anime $id', status: 'watching', imageUrl: image);

AiringEpisode episode(int id, int ep, Duration fromNow) =>
    AiringEpisode(malId: id, episode: ep, airingAt: now.add(fromNow));

HomeWidgets service(FakePlatform platform, {List<AiringCandidate>? candidates}) => HomeWidgets(
      platform: platform,
      loadCandidates: () async => candidates ?? [candidate(1), candidate(2, image: null)],
      loadSchedule: (ids) async => [
        episode(1, 11, const Duration(hours: 6)),
        episode(2, 5, const Duration(days: 1)),
        episode(3, 1, const Duration(hours: 1)),
      ],
      fetchCover: (url, id) async => '/files/widget_covers/$id.jpg',
      clock: () => now,
    );

Future<Map<String, dynamic>?> savedSnapshot() async {
  final raw = (await SharedPreferences.getInstance()).getString(HomeWidgets.snapshotKey);
  return raw == null ? null : jsonDecode(raw) as Map<String, dynamic>;
}

void main() {
  setUpAll(() => S.load(const Locale('en')));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('snapshot', () {
    test('the list\'s episodes of the last week and to come, the earliest first', () {
      final snap = buildSnapshot(
        candidates: [candidate(1), candidate(2)],
        schedule: [
          episode(2, 5, const Duration(days: 1)),
          episode(1, 10, const Duration(days: -8)),
          episode(1, 11, const Duration(days: -2)),
          episode(9, 3, const Duration(hours: 2)),
        ],
        covers: {1: '/c/1.jpg'},
        texts: widgetTexts('en'),
        now: now,
      );
      final eps = snap['episodes']! as List;
      expect(eps.map((e) => '${e['id']}/${e['episode']}'), ['1/11', '2/5'],
          reason: 'older than a week and titles out of the list are left out');
      expect(eps.first['cover'], '/c/1.jpg');
      expect(eps.last['cover'], '');
      expect(eps.first['at'], now.subtract(const Duration(days: 2)).millisecondsSinceEpoch);
      expect(snap['inList'], [1, 2]);
    });

    test('texts are translated, the episode as an Android format', () async {
      final en = widgetTexts('en');
      expect(en['episode'], 'Ep %d');
      expect(en['upcoming'], 'Upcoming episodes');
      await S.load(const Locale('fr', 'FR'));
      expect(widgetTexts('fr_FR')['episode'], 'Ép. %d');
      expect(widgetTexts('fr_FR')['today'], "Aujourd'hui");
      await S.load(const Locale('en'));
    });
  });

  group('refresh', () {
    test('nothing is loaded without widgets on the home screen', () async {
      var loaded = false;
      final platform = FakePlatform();
      final widgets = HomeWidgets(
        platform: platform,
        loadCandidates: () async {
          loaded = true;
          return const [];
        },
      );
      await widgets.refresh();
      expect(loaded, isFalse);
      expect(await savedSnapshot(), isNull);
      expect((await SharedPreferences.getInstance()).getBool(HomeWidgets.activeKey), isFalse);
    });

    test('with widgets: writes the snapshot, covers of the airing titles, redraws', () async {
      final platform = FakePlatform()..widgets = 2;
      var changed = 0;
      final widgets = service(platform)..onActiveChanged = () => changed++;
      await widgets.refresh();
      final snap = await savedSnapshot();
      expect((snap!['episodes'] as List).map((e) => e['id']), [1, 2]);
      expect((snap['episodes'] as List).first['cover'], '/files/widget_covers/1.jpg');
      expect((snap['episodes'] as List).last['cover'], '', reason: 'no picture for anime 2');
      expect(platform.refreshed, 1);
      expect(widgets.active, isTrue);
      expect(changed, 1, reason: 'the background job follows');
      expect((await SharedPreferences.getInstance()).getBool(HomeWidgets.activeKey), isTrue);
    });

    test('the background job only refreshes when widgets were seen, and draws nothing itself',
        () async {
      final platform = FakePlatform()..widgets = 1;
      await service(platform).refresh(background: true);
      expect(await savedSnapshot(), isNull);
      SharedPreferences.setMockInitialValues({HomeWidgets.activeKey: true});
      await service(platform).refresh(background: true);
      expect(await savedSnapshot(), isNotNull);
      expect(platform.refreshed, 0, reason: 'Android redraws on its own schedule');
    });

    test('a failing list keeps the last snapshot', () async {
      final platform = FakePlatform()..widgets = 1;
      await service(platform).refresh();
      final before = await savedSnapshot();
      await HomeWidgets(platform: platform, loadCandidates: () async => throw Exception('offline'))
          .refresh();
      expect(await savedSnapshot(), before);
    });
  });

  group('app', () {
    test('a widget tap opens its payload, at start (once) and while the app runs; a new widget refreshes',
        () async {
      final platform = FakePlatform()
        ..launch = 'anime:53913'
        ..missing = 3
        ..widgets = 1;
      final opened = <String>[];
      final widgets = service(platform)..onOpen = opened.add;
      final lists = ChangeNotifier();
      final accounts = ChangeNotifier();
      await widgets.loadLaunch(retry: Duration.zero);
      expect(widgets.takeLaunch(), 'anime:53913');
      expect(widgets.takeLaunch(), isNull, reason: 'opened once');
      await widgets.start(lists: lists, accounts: accounts);
      expect(opened, isEmpty, reason: 'the home shell opens the launch tap');
      platform.open!('calendar');
      expect(opened, ['calendar']);
      await pumpEventQueue();
      final first = platform.refreshed;
      platform.stale!();
      await Future<void>.delayed(const Duration(milliseconds: 2100));
      await pumpEventQueue();
      expect(platform.refreshed, greaterThan(first));
    });

    testWidgets('the anime page menu adds the anime to the home screen', (tester) async {
      final platform = FakePlatform();
      HomeWidgets.instance = service(platform);
      final data = DetailData(
          id: 53913, category: 'anime', content: MalAnime(id: 53913, title: 'Ken deshita II'));
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(appBar: AppBar(actions: [overflowMenuAction(context, data)!])),
        ),
      ));
      await tester.tap(find.byTooltip(S.current.Show_Menu));
      await tester.pumpAndSettle();
      await tester.tap(find.text(S.current.Hsw_Add_Anime));
      await tester.pumpAndSettle();
      expect(platform.pins, ['53913 Ken deshita II null']);

      platform.pinResult = 'unsupported';
      await tester.tap(find.byTooltip(S.current.Show_Menu));
      await tester.pumpAndSettle();
      await tester.tap(find.text(S.current.Hsw_Add_Anime));
      await tester.pumpAndSettle();
      expect(find.text(S.current.Hsw_Unsupported), findsOneWidget);
    });

    testWidgets('a manga page has no home screen entry', (tester) async {
      HomeWidgets.instance = service(FakePlatform());
      final data =
          DetailData(id: 2, category: 'manga', content: MalAnime(id: 2, title: 'Berserk'));
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(appBar: AppBar(actions: [overflowMenuAction(context, data)!])),
        ),
      ));
      await tester.tap(find.byTooltip(S.current.Show_Menu));
      await tester.pumpAndSettle();
      expect(find.text(S.current.Hsw_Add_Anime), findsNothing);
    });

    testWidgets('the settings add the calendar widget', (tester) async {
      tester.view.physicalSize = const Size(900, 3200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final platform = FakePlatform();
      HomeWidgets.instance = service(platform);
      final prefs = await SharedPreferences.getInstance();
      final bloc = PreferencesBloc(store: PreferencesStore(prefs));
      addTearDown(bloc.close);
      await tester.pumpWidget(BlocProvider.value(
        value: bloc,
        child: const MaterialApp(home: AnimeMangaSettingsPage()),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text(S.current.Hsw_Calendar_Widget));
      await tester.pump();
      expect(platform.pins, ['calendar']);
      platform.calendarPinned = false;
      await tester.tap(find.text(S.current.Hsw_Calendar_Widget));
      await tester.pump();
      expect(find.text(S.current.Hsw_Unsupported), findsOneWidget);
    });
  });
}
