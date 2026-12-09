import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart' show Intl;
import 'package:mywatchlist/generated/l10n.dart';
import 'package:mywatchlist/services/notifications/notification_service.dart';
import 'package:mywatchlist/user/list_cache/list_status_cache.dart';
import 'package:mywatchlist/user/user_manager.dart';
import 'package:mywatchlist/widgets/calendar/airing_schedule.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// One row of the widgets' snapshot.
@immutable
class WidgetEpisode {
  final int malId;
  final String title;
  final String? cover;
  final int episode;
  final DateTime at;

  const WidgetEpisode({
    required this.malId,
    required this.title,
    required this.episode,
    required this.at,
    this.cover,
  });

  Map<String, Object?> toJson() => {
        'id': malId,
        'title': title,
        'cover': cover ?? '',
        'episode': episode,
        'at': at.millisecondsSinceEpoch,
      };
}

/// The texts of the widgets (Android draws them, the app translates them).
Map<String, String> widgetTexts(String locale) {
  final s = S.current;
  return {
    'upcoming': s.Hsw_Upcoming,
    'empty': s.Hsw_Empty,
    'today': s.Today,
    'tomorrow': s.Scf_Tomorrow,
    // Android's String.format: "%d" is the episode.
    'episode': s.Hsw_Episode(-1).replaceFirst('-1', '%d'),
    'pickAnime': s.Hsw_Pick_Anime,
    'locale': locale,
  };
}

/// What the widgets show: the list's titles and their episodes (aired in the last week, or to
/// come), the earliest first. Android filters by the time it draws, so the calendar moves on
/// and the badges show up without the app.
Map<String, Object?> buildSnapshot({
  required List<AiringCandidate> candidates,
  required List<AiringEpisode> schedule,
  required Map<int, String> covers,
  required Map<String, String> texts,
  required DateTime now,
}) {
  final byId = {for (final c in candidates) c.malId: c};
  final from = now.subtract(const Duration(days: 7));
  final episodes = [
    for (final e in schedule)
      if (byId.containsKey(e.malId) && e.airingAt.isAfter(from))
        WidgetEpisode(
          malId: e.malId,
          title: byId[e.malId]!.title,
          cover: covers[e.malId],
          episode: e.episode,
          at: e.airingAt,
        ),
  ]..sort((a, b) => a.at.compareTo(b.at));
  return {
    'updatedAt': now.millisecondsSinceEpoch,
    'inList': [for (final c in candidates) c.malId],
    'episodes': [for (final e in episodes.take(80)) e.toJson()],
    'texts': texts,
  };
}

/// The Android side (`HomeWidgetsChannel.kt`); a fake in tests.
abstract class HomeWidgetsPlatform {
  bool get isSupported;
  Future<int> count();
  Future<void> refresh();
  Future<String> pinAnime({required int malId, required String title, String? cover});
  Future<bool> pinCalendar();
  Future<String?> takePayload();
  /// [onOpen]: a widget tap while the app runs; [onStale]: a widget was added.
  void listen({required void Function(String payload) onOpen, required VoidCallback onStale});
}

class ChannelHomeWidgets implements HomeWidgetsPlatform {
  static const _channel = MethodChannel('com.teen.mywatchlist/home_widgets');

  @override
  bool get isSupported => !kIsWeb && Platform.isAndroid;

  @override
  Future<int> count() async => await _channel.invokeMethod<int>('count') ?? 0;
  @override
  Future<void> refresh() => _channel.invokeMethod<void>('refresh');
  @override
  Future<String> pinAnime({required int malId, required String title, String? cover}) async =>
      await _channel
          .invokeMethod<String>('pinAnime', {'malId': malId, 'title': title, 'cover': cover}) ??
      'unsupported';
  @override
  Future<bool> pinCalendar() async => await _channel.invokeMethod<bool>('pinCalendar') ?? false;
  @override
  Future<String?> takePayload() => _channel.invokeMethod<String>('takePayload');
  @override
  void listen({required void Function(String payload) onOpen, required VoidCallback onStale}) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'open' && call.arguments is String) onOpen(call.arguments as String);
      if (call.method == 'stale') onStale();
    });
  }
}

/// Home screen widgets (#501): the release calendar, and anime widgets (cover, name, a badge
/// when a new episode of a title in the list airs), drawn by Android from a snapshot the app
/// writes in its shared preferences: when it starts, when the list or the account changes, and
/// in its background job ([runWidgetsWorker] in `main.dart`). The lists are the active account's
/// (each tracker shows its own).
class HomeWidgets {
  HomeWidgets({
    HomeWidgetsPlatform? platform,
    Future<List<AiringCandidate>> Function()? loadCandidates,
    Future<List<AiringEpisode>> Function(List<int> malIds)? loadSchedule,
    Future<String?> Function(String url, int malId)? fetchCover,
    DateTime Function()? clock,
  })  : platform = platform ?? ChannelHomeWidgets(),
        _loadCandidates = loadCandidates ?? _activeCandidates,
        _loadSchedule = loadSchedule ?? _schedule,
        _fetchCover = fetchCover ?? downloadCover,
        _clock = clock ?? DateTime.now;

  static HomeWidgets instance = HomeWidgets();

  /// The snapshot Android reads (`WidgetStore.SNAPSHOT_KEY`, without shared_preferences'
  /// "flutter." prefix).
  static const String snapshotKey = 'home_widgets_snapshot_v1';

  /// True while widgets are on the home screen: the background job keeps them fresh.
  static const String activeKey = 'home_widgets_active_v1';

  final HomeWidgetsPlatform platform;
  final Future<List<AiringCandidate>> Function() _loadCandidates;
  final Future<List<AiringEpisode>> Function(List<int> malIds) _loadSchedule;
  final Future<String?> Function(String url, int malId) _fetchCover;
  final DateTime Function() _clock;

  /// Widgets are on the home screen (known after the first [refresh]).
  bool get active => _active;
  bool _active = false;

  /// Called when [active] changes (the background job follows it).
  VoidCallback? onActiveChanged;

  Timer? _debounce;
  Future<void>? _running;

  /// Opens what a widget tap asks (`anime:<id>`, `calendar`), set by the app.
  void Function(String payload)? onOpen;

  String? _launch;

  /// Reads the widget tap that started the app (before `runApp`; never throws). The music
  /// player's engine can run this before the activity registered the channel: asked again for
  /// up to 2 seconds then.
  Future<void> loadLaunch({Duration retry = const Duration(milliseconds: 100)}) async {
    if (!platform.isSupported) return;
    for (var i = 0; i < 20; i++) {
      try {
        _launch = await platform.takePayload().timeout(const Duration(seconds: 1));
        return;
      } on MissingPluginException {
        await Future<void>.delayed(retry);
      } catch (_) {
        return;
      }
    }
  }

  /// The widget tap that started the app, once (the home shell opens it like a notification).
  String? takeLaunch() {
    final launch = _launch;
    _launch = null;
    return launch;
  }

  /// Called once by the app after its first frame: the widget taps while it runs, the widgets'
  /// refresh, and the refreshes when the list or the account changes.
  Future<void> start({Listenable? lists, Listenable? accounts}) async {
    if (!platform.isSupported) return;
    try {
      platform.listen(onOpen: (payload) => onOpen?.call(payload), onStale: _later);
    } catch (e) {
      debugPrint('Home widgets: $e');
    }
    (lists ?? ListStatusCache.instance).addListener(_later);
    (accounts ?? UserManager.instance).addListener(_later);
    unawaited(refresh());
  }

  void _later() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 2), () => unawaited(refresh()));
  }

  /// Writes a new snapshot and redraws the widgets; nothing when none is on the home screen.
  /// Never throws.
  Future<void> refresh({bool background = false}) =>
      _running ??= _refresh(background).whenComplete(() => _running = null);

  Future<void> _refresh(bool background) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!background) {
        final count = await platform.count();
        debugPrint('Home widgets: $count on the home screen');
        await prefs.setBool(activeKey, count > 0);
        if (_active != count > 0) {
          _active = count > 0;
          onActiveChanged?.call();
        }
        if (count == 0) return;
      } else if (prefs.getBool(activeKey) != true) {
        return;
      }
      final candidates = await _loadCandidates();
      final schedule = await _loadSchedule([for (final c in candidates) c.malId]);
      final airing = {for (final e in schedule) e.malId};
      // Covers of the airing titles, four downloads at a time (a missing one is asked again on
      // the next refresh).
      final queue = [
        for (final c in candidates)
          if (c.imageUrl != null && airing.contains(c.malId)) c,
      ];
      final covers = <int, String>{};
      Future<void> worker() async {
        while (queue.isNotEmpty) {
          final c = queue.removeLast();
          final path = await _fetchCover(c.imageUrl!, c.malId);
          if (path != null) covers[c.malId] = path;
        }
      }

      await Future.wait([for (var i = 0; i < 4; i++) worker()]);
      final snapshot = buildSnapshot(
        candidates: candidates,
        schedule: schedule,
        covers: covers,
        texts: widgetTexts(Intl.getCurrentLocale()),
        now: _clock(),
      );
      await prefs.setString(snapshotKey, jsonEncode(snapshot));
      if (!background) await platform.refresh();
    } catch (e) {
      debugPrint('Home widgets: not refreshed ($e)');
    }
  }

  /// "Add to home screen" of an anime page: an anime widget, else a plain shortcut.
  Future<void> pinAnime(BuildContext context,
      {required int malId, required String title, String? coverUrl}) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    String result;
    try {
      final cover =
          coverUrl == null || coverUrl.isEmpty ? null : await _fetchCover(coverUrl, malId);
      result = await platform.pinAnime(malId: malId, title: title, cover: cover);
    } catch (e) {
      result = 'unsupported';
    }
    // Otherwise the launcher asks the user, and Android says when it added the widget
    // (`stale`): the app refreshes then.
    if (result == 'unsupported') {
      messenger?.showSnackBar(SnackBar(content: Text(S.current.Hsw_Unsupported)));
    }
  }

  /// "Calendar widget" of the settings.
  Future<void> pinCalendar(BuildContext context) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    var ok = false;
    try {
      ok = await platform.pinCalendar();
    } catch (_) {}
    if (!ok) messenger?.showSnackBar(SnackBar(content: Text(S.current.Hsw_Unsupported)));
  }

  static Future<List<AiringCandidate>> _activeCandidates() {
    final tracker = NotificationService.candidateTracker(
        UserManager.instance.currentTracker, UserManager.instance.isAuthenticated);
    if (!UserManager.instance.isAuthenticated(tracker)) return Future.value(const []);
    return NotificationService.listCandidates(tracker);
  }

  static Future<List<AiringEpisode>> _schedule(List<int> malIds) async {
    if (malIds.isEmpty) return const [];
    await AiringSchedule.instance.cover(malIds);
    return AiringSchedule.instance.allEpisodes;
  }

  /// The cover file of [malId], kept in the app's files (Android may empty the cache folder).
  static Future<String?> downloadCover(String url, int malId) async {
    try {
      final dir = Directory('${(await getApplicationSupportDirectory()).path}/widget_covers');
      await dir.create(recursive: true);
      final file = File('${dir.path}/$malId.jpg');
      if (await file.exists() && await file.length() > 0) return file.path;
      final response = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 20));
      if (response.statusCode != 200 || response.bodyBytes.isEmpty) return null;
      await file.writeAsBytes(response.bodyBytes);
      return file.path;
    } catch (_) {
      return null;
    }
  }
}
