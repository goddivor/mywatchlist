import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:mywatchlist/services/api/Anilist/anilist_graphql.dart';
import 'package:mywatchlist/services/api/Anilist/anilist_relations_service.dart';

/// AniList's real answers for the franchise of "Otome Game no Hametsu Flag shika Nai Akuyaku
/// Reijou ni Tensei shiteshimatta…" (TV 2020, AniList 104647): the `Media(id:)` of every title
/// the walk asks, with its relations (fetched once from graphql.anilist.co, covers removed).
Map<int, Map<String, dynamic>> hamefuraMedia() {
  final raw = jsonDecode(File('test/units/anilist-fix-graph/fixtures/hamefura_104647.json').readAsStringSync())
      as Map<String, dynamic>;
  return {
    for (final e in (raw['media'] as Map<String, dynamic>).entries) int.parse(e.key): e.value as Map<String, dynamic>,
  };
}

const int hamefuraTv = 104647;

/// Answers the aliased `Media(id:)` parts of each batch from [media]; never the network.
class FixtureAnilist {
  FixtureAnilist(this.media);

  final Map<int, Map<String, dynamic>> media;
  final List<List<int>> requests = [];

  static final RegExp _part = RegExp(r'(m\d+): Media\(id: (\d+)\)');

  Future<http.Response?> send(String body, {required bool auth}) async {
    final query = (jsonDecode(body) as Map)['query'] as String;
    final parts = [for (final m in _part.allMatches(query)) (m.group(1)!, int.parse(m.group(2)!))];
    requests.add([for (final p in parts) p.$2]);
    final data = <String, Object?>{};
    final errors = <Object>[];
    for (final (alias, id) in parts) {
      final m = media[id];
      data[alias] = m;
      if (m == null) errors.add({'message': 'Not Found.', 'status': 404, 'path': [alias]});
    }
    return http.Response(jsonEncode({'data': data, if (errors.isNotEmpty) 'errors': errors}), 200,
        headers: {'content-type': 'application/json'});
  }
}

/// A relations service on [FixtureAnilist], with no disk.
AnilistRelationsService fixtureService(FixtureAnilist anilist) => AnilistRelationsService(
      client: AnilistGraphql(sender: anilist.send),
      store: _NoStore(),
      titleLang: () => 'romaji',
      adult: () => false,
      rootOf: (_) => null,
    );

class _NoStore implements AnilistRelationsStore {
  @override
  Future<Map<String, dynamic>?> read(String key, Duration maxAge) async => null;

  @override
  Future<void> write(String key, Map<String, dynamic> json, Duration maxAge) async {}
}
