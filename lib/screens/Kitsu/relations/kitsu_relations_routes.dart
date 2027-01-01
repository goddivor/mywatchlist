import 'package:flutter/material.dart';
import 'package:mywatchlist/services/api/Kitsu/kitsu_graphql.dart' show KitsuMediaKind;
import 'package:mywatchlist/widgets/Kitsu/kitsu_open.dart';

/// Opens the watch order of the Kitsu title [mediaId] (`kind` is `anime` or `manga`, [title] in
/// the app bar while it loads); [graph] opens its relation graph instead.
///
/// Entry point of the watch order unit: until it lands, the title page opens.
Future<void> openKitsuWatchOrder(
  BuildContext context, {
  required String mediaId,
  required String kind,
  required String title,
  bool graph = false,
}) =>
    openKitsuTitle(
      context,
      kind: kind == 'manga' ? KitsuMediaKind.manga : KitsuMediaKind.anime,
      id: mediaId,
      title: title,
    );
