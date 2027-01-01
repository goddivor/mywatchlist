import 'package:flutter/material.dart';
import 'package:mywatchlist/generated/l10n.dart';
import 'package:mywatchlist/screens/Anilist/detail/anilist_detail_data.dart';
import 'package:mywatchlist/screens/Anilist/detail/anilist_detail_host.dart';
import 'package:mywatchlist/screens/Anilist/detail/anilist_detail_sections.dart';
import 'package:mywatchlist/screens/Anilist/detail/anilist_detail_widgets.dart';
import 'package:mywatchlist/services/api/Anilist/anilist_list_service.dart' show anilistMediaType, anilistStatus;
import 'package:mywatchlist/services/api/Anilist/anilist_media_detail.dart';
import 'package:mywatchlist/widgets/Anilist/media/anilist_media_format.dart';
import 'package:mywatchlist/widgets/Anilist/search/anilist_labels.dart';
import 'package:mywatchlist/widgets/user/list/list_entry_view.dart';

/// The card view of a title AniList links to, with the user's list status (as this page left
/// it) and [caption] under the title (relation, rating), else its format.
ListEntryView anilistLinkedEntry(AnilistDetailData data, AnilistTitleRef ref, {String? caption}) => ListEntryView(
      id: ref.id,
      category: ref.category,
      title: ref.title,
      imageUrl: ref.coverUrl,
      largeImageUrl: ref.coverUrl,
      mediaType: anilistMediaType(ref.format),
      genres: [
        if (caption != null && caption.isNotEmpty)
          caption
        else if (ref.format != null)
          AnilistLabels.format(ref.format!)
        else if (ref.year != null)
          '${ref.year}',
      ],
      status: anilistStatus(data.statusOf(ref)),
    );

/// Related: every related title, prequels and sequels first, each with its relation; the
/// arrow lists them by relation. Watch order and the relation graph open from the title row.
AnilistDetailSection? anilistRelatedSection(AnilistDetailData data, AnilistDetailHost host) {
  final d = data.detail;
  if (d == null || d.relations.isEmpty) return null;
  final relations = d.sortedRelations;
  final s = S.current;
  return AnilistDetailSection(
    AnilistSectionType.related,
    AnilistEntryCardRow(
      entries: [
        for (final r in relations) anilistLinkedEntry(data, r.media, caption: AnilistMediaFormat.relation(r.type)),
      ],
      onOpen: (i) => host.openTitle(relations[i].media),
      onEdit: data.signedIn ? (i) => host.editLinked(relations[i].media) : null,
    ),
    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
      IconButton(
        tooltip: s.Skd_Watch_Order,
        onPressed: host.openWatchOrder,
        icon: const Icon(Icons.format_list_numbered_rounded),
      ),
      IconButton(
        tooltip: s.Alt_Relation_Graph,
        onPressed: () => host.openWatchOrder(graph: true),
        icon: const Icon(Icons.account_tree_outlined),
      ),
    ]),
    onViewAll: (context) => Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => AnilistRelationsScreen(data: data, host: host),
    )),
  );
}

/// Every related title of the page grouped by relation (sequels, prequels, source…), in
/// grids of the list's cards.
class AnilistRelationsScreen extends StatelessWidget {
  final AnilistDetailData data;
  final AnilistDetailHost host;

  const AnilistRelationsScreen({super.key, required this.data, required this.host});

  @override
  Widget build(BuildContext context) {
    final d = data.detail!;
    final groups = <String, List<AnilistRelation>>{};
    for (final r in d.sortedRelations) {
      groups.putIfAbsent(r.type, () => []).add(r);
    }
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(S.current.Dh_Tab_Related)),
      body: CustomScrollView(
        slivers: [
          for (final MapEntry(key: type, value: items) in groups.entries) ...[
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(anilistDetailPadding + 10, 18, anilistDetailPadding, 10),
                child: Text(AnilistMediaFormat.relation(type), style: theme.textTheme.titleMedium),
              ),
            ),
            SliverToBoxAdapter(
              child: AnilistEntryCardRow(
                entries: [for (final r in items) anilistLinkedEntry(data, r.media)],
                onOpen: (i) => host.openTitle(items[i].media),
                onEdit: data.signedIn ? (i) => host.editLinked(items[i].media) : null,
              ),
            ),
          ],
          const SliverToBoxAdapter(child: SizedBox(height: 32)),
        ],
      ),
    );
  }
}

/// Recommendations: AniList users' picks for the title with their rating; the arrow opens
/// all of them, with the votes and "Recommend a title".
AnilistDetailSection? anilistRecommendationsSection(AnilistDetailData data, AnilistDetailHost host) {
  final d = data.detail;
  if (d == null || d.recommendations.isEmpty) return null;
  final recs = d.recommendations;
  return AnilistDetailSection(
    AnilistSectionType.recommendations,
    AnilistEntryCardRow(
      entries: [for (final r in recs) anilistLinkedEntry(data, r.media, caption: anilistRatingCaption(r))],
      onOpen: (i) => host.openTitle(recs[i].media),
      onEdit: data.signedIn ? (i) => host.editLinked(recs[i].media) : null,
    ),
    onViewAll: (_) => host.openAllRecommendations(),
  );
}

/// "▲ 1,208": the community rating of a recommendation.
String anilistRatingCaption(AnilistRecommendation r) =>
    '${r.rating >= 0 ? '▲' : '▼'} ${AnilistMediaFormat.compact(r.rating.abs())}';
