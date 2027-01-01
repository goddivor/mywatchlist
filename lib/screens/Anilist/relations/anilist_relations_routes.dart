import 'package:flutter/material.dart';

/// Opens the watch order of the AniList title [mediaId] ([title] in the app bar); [graph]
/// opens its relation graph instead.
///
/// Placeholder of the AniList rework: the relations unit replaces its body with the
/// franchise walk, the watch order screen and the graph. Callers keep this signature.
Future<void> openAnilistWatchOrder(
  BuildContext context, {
  required int mediaId,
  required String title,
  bool graph = false,
}) async {}
