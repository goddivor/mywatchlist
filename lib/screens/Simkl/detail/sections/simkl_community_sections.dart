import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mywatchlist/generated/l10n.dart';
import 'package:mywatchlist/screens/Simkl/detail/sections/simkl_info_sections.dart' show simklDay;
import 'package:mywatchlist/screens/Simkl/detail/simkl_detail_data.dart';
import 'package:mywatchlist/screens/Simkl/detail/simkl_detail_host.dart';
import 'package:mywatchlist/screens/Simkl/detail/simkl_detail_sections.dart';
import 'package:mywatchlist/services/api/SimKl/simkl_detail_models.dart';
import 'package:mywatchlist/services/api/SimKl/tmdb/simkl_tmdb_title.dart';
import 'package:mywatchlist/widgets/Simkl/detail/simkl_detail_widgets.dart';
import 'package:mywatchlist/widgets/Simkl/media/simkl_media_format.dart';
import 'package:mywatchlist/widgets/Simkl/media/simkl_media_sections.dart';
import 'package:mywatchlist/widgets/common/app_colors.dart';

/// A TMDB review in the card of simkl.com's reviews (its 0-10 rating as the overall score).
SimklReview simklReviewOfTmdb(SimklTmdbReview r) => SimklReview(
      author: r.author,
      avatarUrl: r.avatarUrl,
      date: r.createdAt == null ? null : simklDay(r.createdAt!.toLocal()),
      url: r.url,
      overall: r.rating?.round(),
      text: r.content,
      truncated: r.content.length > 600,
    );

/// Every review of the strip: simkl.com's first ones, then TMDB's.
List<SimklReview> simklReviews(SimklDetailData data) => [
      ...?data.page?.reviews?.items,
      for (final r in data.tmdb?.reviews ?? const <SimklTmdbReview>[]) simklReviewOfTmdb(r),
    ];

/// Reviews: simkl.com's summary and reviews, then TMDB's; the arrow opens every review.
SimklDetailSection? simklReviewsSection(SimklDetailData data, SimklDetailHost host) {
  final items = simklReviews(data);
  if (items.isEmpty) return null;
  final summary = data.page?.reviews?.summary;
  return SimklDetailSection(
    SimklSectionType.reviews,
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (summary != null) SimklReviewSummaryRow(summary),
        SimklStrip(
          height: 300,
          itemCount: items.length,
          itemBuilder: (context, i) => SimklReviewCard(
            review: items[i],
            onOpen: items[i].url != null && i >= (data.page?.reviews?.items.length ?? 0)
                ? () => host.openUrl(items[i].url!)
                : host.openReviews,
          ),
        ),
      ],
    ),
    onViewAll: (_) => host.openReviews(),
  );
}

/// Forums: simkl.com's comments and memos, loaded when the section comes near the screen.
SimklDetailSection? simklForumsSection(SimklDetailData data, SimklDetailHost host) {
  final counters = data.page?.counters;
  final comments = (counters?.comments ?? 0) > 0;
  final memos = (counters?.memos ?? 0) > 0;
  if (!comments && !memos) return null;
  final slug = data.title?.slug ?? data.slug;
  return SimklDetailSection(
    SimklSectionType.forums,
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (comments)
          SimklLazyLoad<List<SimklComment>>(
            load: () => host.service.comments(data.simklId, slug, kind: data.kind),
            builder: (context, items, done) {
              if (!done) return const SimklBlockSkeleton(height: 120);
              if (items == null || items.isEmpty) return const SizedBox.shrink();
              return _ForumBlock(
                title: S.current.Smp_Comments_Count(counters!.comments!, SimklFormat.count(counters.comments!)),
                onViewAll: host.openComments,
                children: [for (final c in items.take(3)) SimklCommentTile(c)],
              );
            },
          ),
        if (memos)
          SimklLazyLoad<List<SimklMemo>>(
            load: () => host.service.memos(data.simklId, slug, kind: data.kind),
            builder: (context, items, done) {
              if (!done) return const SimklBlockSkeleton(height: 120);
              if (items == null || items.isEmpty) return const SizedBox.shrink();
              final top = [...items]..sort((a, b) => b.likes.compareTo(a.likes));
              return _ForumBlock(
                title: S.current.Smp_Memos_Count(counters!.memos!, SimklFormat.count(counters.memos!)),
                onViewAll: host.openMemos,
                children: [for (final m in top.take(5)) SimklMemoTile(m)],
              );
            },
          ),
      ],
    ),
    onViewAll: (_) => comments ? host.openComments() : host.openMemos(),
  );
}

class _ForumBlock extends StatelessWidget {
  final String title;
  final VoidCallback onViewAll;
  final List<Widget> children;

  const _ForumBlock({required this.title, required this.onViewAll, required this.children});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(simklDetailPadding + 10, 4, simklDetailPadding, 4),
          child: Row(children: [
            Expanded(child: Text(title, style: theme.textTheme.titleSmall)),
            TextButton(onPressed: onViewAll, child: Text(S.current.Smp_View_All)),
          ]),
        ),
        ...children,
      ],
    );
  }
}

/// Stats: simkl.com's watchers by list status as the MAL page's bars, the community counters
/// and the drop rate.
SimklDetailSection? simklStatsSection(SimklDetailData data, SimklDetailHost host) {
  final watchers = data.page?.watchers;
  final counters = data.page?.counters;
  final drop = data.title?.dropRate;
  final counterRow = <SimklCounter>[
    if ((counters?.reactions ?? 0) > 0)
      SimklCounter(Icons.emoji_emotions_outlined,
          S.current.Smp_Reactions_Count(counters!.reactions!, SimklFormat.count(counters.reactions!)),
          () => host.openUrl(data.pageUrl)),
    if ((counters?.reviews ?? 0) > 0)
      SimklCounter(Icons.rate_review_outlined,
          S.current.Smp_Reviews_Count(counters!.reviews!, SimklFormat.count(counters.reviews!)), host.openReviews),
    if ((counters?.comments ?? 0) > 0)
      SimklCounter(Icons.forum_outlined,
          S.current.Smp_Comments_Count(counters!.comments!, SimklFormat.count(counters.comments!)), host.openComments),
    if ((counters?.memos ?? 0) > 0)
      SimklCounter(Icons.sticky_note_2_outlined,
          S.current.Smp_Memos_Count(counters!.memos!, SimklFormat.count(counters.memos!)), host.openMemos),
  ];
  final hasWatchers = watchers != null && (watchers.total ?? watchers.sum) > 0;
  if (!hasWatchers && counterRow.isEmpty) return null;
  return SimklDetailSection(
    SimklSectionType.stats,
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hasWatchers) SimklWatcherBars(watchers: watchers, dropRate: drop),
        if (counterRow.isNotEmpty) ...[
          const SizedBox(height: 12),
          SimklCountersRow(counterRow),
        ],
      ],
    ),
  );
}

/// The MAL page's list-status bars, from simkl.com's watchers.
class SimklWatcherBars extends StatelessWidget {
  final SimklWatchers watchers;
  final double? dropRate;
  static const double _maxBar = 150;

  const SimklWatcherBars({super.key, required this.watchers, this.dropRate});

  static ListStatusTone _tone(SimklWatcherStatus s) => switch (s) {
        SimklWatcherStatus.watching => ListStatusTone.watching,
        SimklWatcherStatus.planToWatch => ListStatusTone.planned,
        SimklWatcherStatus.completed => ListStatusTone.completed,
        SimklWatcherStatus.onHold => ListStatusTone.onHold,
        SimklWatcherStatus.dropped => ListStatusTone.dropped,
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = AppColors.of(context);
    final locale = Localizations.localeOf(context).toString();
    final compact = NumberFormat.compact(locale: locale);
    final total = (watchers.total ?? watchers.sum).toDouble();
    final buckets = watchers.buckets;
    final maxValue = buckets.fold<double>(1, (m, b) => b.users > m ? b.users.toDouble() : m);
    final small = theme.textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        children: [
          SizedBox(
            height: _maxBar + 90,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final b in buckets)
                  Expanded(
                    child: Semantics(
                      label: '${SimklFormat.watcherStatus(b.status)}: ${compact.format(b.users)}',
                      excludeSemantics: true,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              SimklFormat.percent(b.percent ?? (total > 0 ? b.users * 100 / total : 0)),
                              style: small,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Container(
                            height: (b.users / maxValue * _maxBar).clamp(2.0, _maxBar),
                            width: 22,
                            decoration: BoxDecoration(
                              color: colors.status(_tone(b.status)).color,
                              borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
                            ),
                          ),
                          const SizedBox(height: 6),
                          SizedBox(
                            height: 30,
                            child: Text(SimklFormat.watcherStatus(b.status),
                                textAlign: TextAlign.center,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelSmall),
                          ),
                          Text(compact.format(b.users), style: theme.textTheme.labelMedium),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text(
            [
              '${S.current.Smp_Total} ${SimklFormat.count(total.round())}',
              if (dropRate != null) '${S.current.Smp_Drop_Rate} ${SimklFormat.percent(dropRate!)}',
            ].join(' · '),
            style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

/// One rating source of the Score stats section.
@immutable
class SimklScoreSource {
  final String name;
  final double rating;
  final int? votes;

  const SimklScoreSource(this.name, this.rating, this.votes);
}

/// The ratings of the title: Simkl's, IMDb's and MyAnimeList's (as Simkl gives them), TMDB's.
List<SimklScoreSource> simklScoreSources(SimklDetailData data) {
  final t = data.title;
  final tm = data.tmdb;
  return [
    if (t?.simklRating case final r?) SimklScoreSource('Simkl', r.rating, r.votes),
    if (t?.imdbRating case final r?) SimklScoreSource(S.current.Smp_Imdb, r.rating, r.votes),
    if (t?.malRating case final r?) SimklScoreSource(S.current.Smp_Mal, r.rating, r.votes),
    if (tm != null && (tm.voteAverage ?? 0) > 0 && tm.voteCount > 0) SimklScoreSource('TMDB', tm.voteAverage!, tm.voteCount),
  ];
}

/// Score stats: one bar out of 10 per rating source, with its votes.
SimklDetailSection? simklScoreStatsSection(SimklDetailData data, SimklDetailHost host) {
  final sources = simklScoreSources(data);
  if (sources.isEmpty) return null;
  return SimklDetailSection(SimklSectionType.scoreStats, SimklScoreBars(sources: sources));
}

class SimklScoreBars extends StatelessWidget {
  final List<SimklScoreSource> sources;

  const SimklScoreBars({super.key, required this.sources});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: simklDetailPadding + 10),
      child: Column(
        children: [
          for (final s in sources)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text(s.name, style: theme.textTheme.titleSmall)),
                      Icon(Icons.star_rounded, size: 18, color: colors.score.color),
                      const SizedBox(width: 2),
                      Text(SimklFormat.score(s.rating), style: theme.textTheme.titleMedium),
                      Text(' / 10', style: theme.textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: (s.rating / 10).clamp(0.0, 1.0),
                      minHeight: 8,
                      color: colors.score.color,
                      backgroundColor: scheme.surfaceContainerHighest,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    s.votes == null || s.votes == 0 ? S.current.Skd_Votes_None : SimklFormat.votes(s.votes!),
                    style: theme.textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
