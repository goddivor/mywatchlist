import 'package:flutter/material.dart';
import 'package:mywatchlist/generated/l10n.dart';
import 'package:mywatchlist/screens/Anilist/detail/anilist_detail_data.dart';
import 'package:mywatchlist/screens/Anilist/detail/anilist_detail_host.dart';
import 'package:mywatchlist/screens/Anilist/detail/anilist_detail_sections.dart';
import 'package:mywatchlist/screens/Anilist/detail/anilist_detail_widgets.dart';
import 'package:mywatchlist/services/api/Anilist/anilist_social_service.dart';
import 'package:mywatchlist/widgets/Anilist/anilist_thread_tile.dart';
import 'package:mywatchlist/widgets/Anilist/media/anilist_media_format.dart';
import 'package:mywatchlist/widgets/Anilist/search/anilist_labels.dart';
import 'package:mywatchlist/widgets/Anilist/social/anilist_activity_tile.dart';
import 'package:mywatchlist/widgets/Anilist/social/anilist_links.dart' show openAnilistUser;
import 'package:mywatchlist/widgets/Anilist/social/anilist_review_tile.dart';
import 'package:mywatchlist/widgets/common/app_colors.dart';
import 'package:mywatchlist/widgets/common/app_image.dart';

/// Reviews: AniList's most helpful reviews of the title (a tap opens the review in the app);
/// the arrow opens every review, with its sorts and "Write a review".
AnilistDetailSection? anilistReviewsSection(AnilistDetailData data, AnilistDetailHost host) {
  final d = data.detail;
  if (d == null || d.reviews.isEmpty) return null;
  return AnilistDetailSection(
    AnilistSectionType.reviews,
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [for (final r in d.reviews.take(3)) AnilistReviewTile(review: r, showMedia: false)],
    ),
    onViewAll: (_) => host.openAllReviews(),
  );
}

/// Forums: the title's forum threads (stickies first, then by last reply), a tap opens the
/// thread in the app; the arrow every thread of the title.
AnilistDetailSection? anilistForumsSection(AnilistDetailData data, AnilistDetailHost host) {
  final d = data.detail;
  if (d == null || d.threads.isEmpty) return null;
  return AnilistDetailSection(
    AnilistSectionType.forums,
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [for (final t in d.threads) AnilistThreadTile(thread: t)],
    ),
    onViewAll: (_) => host.openAllThreads(),
  );
}

/// Following (the MAL page's User updates): the entries of the users the viewer follows on
/// the title (status, progress, score in their own format), then the title's recent activity
/// on AniList, read when the section comes near the screen.
AnilistDetailSection? anilistFollowingSection(AnilistDetailData data, AnilistDetailHost host) {
  final d = data.detail;
  if (d == null) return null;
  return AnilistDetailSection(
    AnilistSectionType.following,
    Builder(builder: (context) {
      final theme = Theme.of(context);
      final scheme = theme.colorScheme;
      final colors = AppColors.of(context);
      const inset = anilistDetailPadding + 10;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (data.signedIn) ...[
            if (d.following.isEmpty)
              AnilistDetailMessage(S.current.Amp_No_Following)
            else
              for (final f in d.following.take(10))
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: inset),
                  leading: ClipOval(
                    child: AppImage(
                      url: f.user.avatarUrl,
                      width: 40,
                      height: 40,
                      placeholderColor: scheme.surfaceContainerHighest,
                    ),
                  ),
                  title: Text(f.user.name),
                  subtitle: f.status == null
                      ? null
                      : Text(
                          [
                            AnilistLabels.listStatus(f.status!, anime: d.isAnime),
                            if (f.progress > 0 && f.status != 'COMPLETED')
                              d.total > 0 ? '${f.progress} / ${d.total}' : '${f.progress}',
                          ].join(' · '),
                          style: TextStyle(color: colors.statusOf(f.status)?.color),
                        ),
                  trailing: AnilistUserScore(
                    raw: f.scoreRaw,
                    format: f.scoreFormat,
                    style: theme.textTheme.titleSmall?.copyWith(color: scheme.primary),
                  ),
                  onTap: () => openAnilistUser(context, f.user.name),
                ),
            const SizedBox(height: 12),
          ],
          Padding(
            padding: const EdgeInsets.fromLTRB(inset, 0, anilistDetailPadding, 4),
            child: Row(children: [
              Expanded(child: Text(S.current.Amp_Recent_Activity, style: theme.textTheme.titleSmall)),
              TextButton(onPressed: host.openActivity, child: Text(S.current.Smp_View_All)),
            ]),
          ),
          AnilistLazyLoad<List<AnilistActivity>>(
            key: ValueKey(('anilist-activity', d.id, host.generation)),
            load: () async => (await host.social.activities(mediaId: d.id, perPage: 4)).items,
            builder: (context, items, done) {
              if (!done) return const AnilistBlockSkeleton(height: 120);
              if (items == null || items.isEmpty) return AnilistDetailMessage(S.current.Alt_No_Activity);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final a in items)
                    AnilistActivityTile(activity: a, onChanged: (_) {}, service: host.social),
                ],
              );
            },
          ),
        ],
      );
    }),
  );
}
