import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:mywatchlist/services/api/SimKl/tmdb/simkl_tmdb_models.dart';
import 'package:mywatchlist/services/api/SimKl/tmdb/simkl_tmdb_title.dart';
import 'package:mywatchlist/services/api/meta/meta_api.dart' show MetaApi, MetaArt;

export 'package:mywatchlist/services/api/SimKl/tmdb/simkl_tmdb_models.dart';
export 'package:mywatchlist/services/api/SimKl/tmdb/simkl_tmdb_title.dart';

/// One GET of the metadata API; tests pass a fake.
typedef SimklTmdbFetch = Future<http.Response> Function(Uri uri);

/// TMDB data of the Simkl pages, through MyWatchList's metadata API
/// (`meta.mywatchlist.goddivor.dev/tmdb/...`, which holds the TMDB key):
///
/// - `/tmdb/person/{id}`: the person with `images`, `combined_credits`, `external_ids`,
///   `translations`;
/// - `/tmdb/movie/{id}`, `/tmdb/tv/{id}`, `/tmdb/tv/{id}/season/{n}`: TMDB's objects (with
///   `credits` / `aggregate_credits`).
///
/// Every route gets `lang` (the app's language, as [MetaApi.language] writes it). Answers are
/// kept for the session, and a request already running is shared. A failure or a 404 gives
/// null (not kept: the next page asks again).
class SimklTmdbClient {
  SimklTmdbClient({SimklTmdbFetch? fetch, String Function()? language, String? host})
      : _fetch = fetch ?? _defaultFetch,
        _language = language ?? (() => MetaApi.language),
        _host = host ?? MetaApi.host;

  /// Shared instance; tests build their own (or replace this one) with a fake fetch.
  static SimklTmdbClient instance = SimklTmdbClient();

  final SimklTmdbFetch _fetch;
  final String Function() _language;
  final String _host;

  final Map<String, Object> _done = {};
  final Map<String, Future<Object?>> _running = {};
  final Map<String, SimklTmdbPerson> _people = {};
  final Map<String, SimklTmdbTitle> _titles = {};
  final Map<int, MetaArt> _art = {};

  /// Number of network requests made (tests).
  @visibleForTesting
  int requests = 0;

  static final http.Client _client = http.Client();

  static Future<http.Response> _defaultFetch(Uri uri) =>
      _client.get(uri).timeout(const Duration(seconds: 15));

  String get language => _language();

  /// The raw JSON of `/tmdb/person/{id}`.
  Future<Map<String, Object?>?> personJson(int id) => _map('/tmdb/person/$id');

  /// The person [id], null when the API does not answer or TMDB has no such person.
  Future<SimklTmdbPerson?> person(int id) async {
    final lang = language;
    final key = '$id:$lang';
    final known = _people[key];
    if (known != null) return known;
    final json = await _map('/tmdb/person/$id');
    final person = SimklTmdbPerson.fromJson(json, language: lang);
    if (person != null) _people[key] = person;
    return person;
  }

  /// The person when it is already loaded this session (no request).
  SimklTmdbPerson? peekPerson(int id) => _people['$id:$language'];

  Future<Map<String, Object?>?> movie(int id) => _map('/tmdb/movie/$id');

  Future<Map<String, Object?>?> tv(int id) => _map('/tmdb/tv/$id');

  Future<Map<String, Object?>?> season(int tvId, int number) => _map('/tmdb/tv/$tvId/season/$number');

  /// Cast and crew of a movie (`credits`) or a show (`aggregate_credits`); null on failure.
  Future<SimklTmdbCredits?> credits(int tmdbId, {required bool isTv}) async {
    final json = isTv ? await tv(tmdbId) : await movie(tmdbId);
    return json == null ? null : SimklTmdbCredits.fromJson(json);
  }

  /// The TMDB movie or show of a title page (the whole bundle, parsed once per language);
  /// null when the API does not answer or TMDB has no such entry.
  Future<SimklTmdbTitle?> title(SimklTmdbTarget target) async {
    final key = '${target.path}:$language';
    final known = _titles[key];
    if (known != null) return known;
    final json = await _map(target.path);
    final parsed = SimklTmdbTitle.fromJson(json, isTv: target.isTv);
    if (parsed != null) _titles[key] = parsed;
    return parsed;
  }

  /// The title when it is already loaded this session (no request).
  SimklTmdbTitle? peekTitle(SimklTmdbTarget target) => _titles['${target.path}:$language'];

  /// Logos and banner of the Simkl title [simklId] (`/art/simkl/{id}`); empty when the API has
  /// none or does not answer (a failure is asked again next time).
  Future<MetaArt> art(int simklId) async {
    final known = _art[simklId];
    if (known != null) return known;
    final json = await _map('/art/simkl/$simklId');
    if (json == null) return MetaArt.empty;
    final art = MetaArt.fromJson(json);
    _art[simklId] = art;
    return art;
  }

  /// The art when it is already loaded this session (no request).
  MetaArt? peekArt(int simklId) => _art[simklId];

  /// Forgets every answer (sign-out, memory pressure, tests).
  void clear() {
    _done.clear();
    _people.clear();
    _titles.clear();
    _art.clear();
  }

  Future<Map<String, Object?>?> _map(String path) async {
    final body = await _get(path);
    return body is Map ? body.cast<String, Object?>() : null;
  }

  Future<Object?> _get(String path) {
    final lang = language;
    final key = '$path?$lang';
    final done = _done[key];
    if (done != null) return SynchronousFuture<Object?>(done);
    final running = _running[key];
    if (running != null) return running;
    final future = _load(Uri.https(_host, path, {'lang': lang})).then((value) {
      if (value != null) _done[key] = value;
      return value;
    }).whenComplete(() {
      _running.remove(key); // a block: returning the removed future would wait on itself
    });
    _running[key] = future;
    return future;
  }

  Future<Object?> _load(Uri uri) async {
    requests++;
    try {
      final res = await _fetch(uri);
      if (res.statusCode != 200) return null;
      final text = utf8.decode(res.bodyBytes);
      // A person with a long filmography is a few hundred kB: decode it off the UI isolate.
      return text.length > 128 * 1024 ? await compute(_decode, text) : _decode(text);
    } catch (e) {
      if (kDebugMode) debugPrint('SimklTmdbClient: $uri: $e');
      return null;
    }
  }
}

Object? _decode(String body) => jsonDecode(body);
