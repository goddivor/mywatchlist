import 'package:flutter/material.dart';
import 'package:mywatchlist/services/api/SimKl/simkl_kind.dart';
import 'package:mywatchlist/services/api/SimKl/simkl_list_service.dart';
import 'package:mywatchlist/widgets/Simkl/edit/simkl_editor.dart';
import 'package:mywatchlist/widgets/user/edit/quick_edit_sheet.dart';
import 'package:mywatchlist/widgets/user/list/list_entry_view.dart';
import 'package:mywatchlist/widgets/user/list/user_list_adapter.dart';

export 'package:mywatchlist/widgets/Simkl/edit/simkl_editor.dart' show simklAddStatusFor, simklStatusesFor;

/// Opens the Simkl edit sheet of [entry] (status, episodes watched, score, remove) in the same
/// draggable Quick Edit sheet as MyAnimeList, and reports what was saved. An entry without a
/// status is created on Add. The entry's category picks the list (shows, anime or movies); a
/// movie has no episodes and only Plan to watch, Completed and Dropped.
Future<ListEditResult> showSimklEditSheet(
  BuildContext context,
  ListEntryView entry, {
  SimklListService? service,
}) async {
  final lists = service ?? SimklListService.of(SimklKind.ofCategory(entry.category));
  final result = await showQuickEditModalSheet<ListEditResult>(
    context: context,
    builder: (_, scrollController, controls) => SimklEditor(
      entry: entry,
      service: lists,
      scrollController: scrollController,
      controls: controls,
    ),
  );
  return result ?? const ListEditUnchanged();
}
