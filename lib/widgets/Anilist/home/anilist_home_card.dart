import 'package:flutter/material.dart';
import 'package:mywatchlist/generated/l10n.dart';
import 'package:mywatchlist/pages/Anilist/anilist_media_page.dart' show openAnilistMediaPage;
import 'package:mywatchlist/services/api/Anilist/anilist_media.dart';
import 'package:mywatchlist/widgets/Anilist/media/anilist_media_format.dart';
import 'package:mywatchlist/widgets/Anilist/search/anilist_result_tiles.dart' show anilistScoreRole;
import 'package:mywatchlist/widgets/common/app_colors.dart';
import 'package:mywatchlist/widgets/common/app_image.dart';
import 'package:mywatchlist/widgets/loading/shimmercolor.dart';

/// Opens the AniList title page of [media] (its title and cover show while it loads).
void openAnilistHomeTitle(BuildContext context, AnilistMedia media) =>
    openAnilistMediaPage(context, id: media.id, title: media.title, coverUrl: media.coverUrl);

/// Title row of an AniList home section, drawn like MyAnimeList's home headers: the title and,
/// when [onTap] opens the whole list, the "View all" arrow. The whole row is the tap target.
class AnilistHomeHeader extends StatelessWidget {
  final String title;
  final VoidCallback? onTap;

  const AnilistHomeHeader({super.key, required this.title, this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final row = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(title, style: theme.textTheme.titleLarge, maxLines: 2, overflow: TextOverflow.ellipsis),
            ),
          ),
          if (onTap != null)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 8),
              child: Icon(
                Icons.arrow_forward_rounded,
                size: 22,
                color: theme.colorScheme.onSurfaceVariant,
                semanticLabel: S.current.Hw_View_All,
              ),
            ),
        ],
      ),
    );
    if (onTap == null) return row;
    return InkWell(onTap: onTap, child: row);
  }
}

/// An AniList title on the home, drawn like MyAnimeList's compact home card: the cover with
/// the title over a bottom scrim, AniList's score (a percentage in anilist.co's colours) and
/// popularity top-start, an optional band along the top (air time, next episode), an optional
/// progress bar and an optional action bottom-end.
class AnilistHomeCard extends StatelessWidget {
  final String title;
  final String? coverUrl;

  /// AniList's score, 0-100.
  final int? score;
  final int? popularity;

  /// Text of the top band (air time, next episode, countdown).
  final String? band;

  /// Watched part (0-1), drawn along the top of the cover.
  final double? progress;

  /// Bottom-end action (mark the next episode watched).
  final Widget? action;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  static const double radius = 6;

  const AnilistHomeCard({
    super.key,
    required this.title,
    required this.onTap,
    this.coverUrl,
    this.score,
    this.popularity,
    this.band,
    this.progress,
    this.action,
    this.onLongPress,
  });

  /// The card of a catalogue title; a tap opens its AniList page.
  factory AnilistHomeCard.media(
    BuildContext context,
    AnilistMedia media, {
    Key? key,
    String? band,
    VoidCallback? onTap,
  }) =>
      AnilistHomeCard(
        key: key,
        title: media.title,
        coverUrl: media.coverUrl,
        score: media.score == null ? null : (media.score! * 10).round(),
        popularity: media.popularity,
        band: band,
        onTap: onTap ?? () => openAnilistHomeTitle(context, media),
      );

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tokens = AppColors.of(context);
    final borderRadius = BorderRadius.circular(radius);
    final band = this.band;
    final progress = this.progress;
    final badgeTop = band != null ? 22.0 : 6.0;
    return Padding(
      padding: const EdgeInsets.only(top: 4, left: 6, right: 6),
      child: Stack(
        fit: StackFit.expand,
        children: [
          AppImage(
            url: coverUrl,
            borderRadius: borderRadius,
            placeholderColor: scheme.surfaceContainerHighest,
            semanticLabel: title,
          ),
          PositionedDirectional(
            start: 0,
            end: 0,
            bottom: 0,
            height: 84,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: const BorderRadius.vertical(bottom: Radius.circular(radius)),
                  gradient: tokens.bottomScrimGradient,
                ),
              ),
            ),
          ),
          if (band != null)
            PositionedDirectional(
              top: 0,
              start: 0,
              end: 0,
              height: 20,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: tokens.imageScrim,
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(radius)),
                  ),
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Text(band, maxLines: 1, style: TextStyle(color: tokens.onImageScrim, fontSize: 10)),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          if (progress != null)
            PositionedDirectional(
              top: band != null ? 20 : 0,
              start: 2,
              end: 2,
              height: 3,
              child: IgnorePointer(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(value: progress.clamp(0.0, 1.0), minHeight: 3),
                ),
              ),
            ),
          if (score != null || (popularity ?? 0) > 0)
            PositionedDirectional(
              top: badgeTop,
              start: 5,
              child: _ScoreBadge(score: score, popularity: popularity),
            ),
          Positioned.fill(
            child: Semantics(
              button: true,
              label: title,
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  borderRadius: borderRadius,
                  splashColor: AppColors.imageSplash,
                  highlightColor: AppColors.imageHighlight,
                  onTap: onTap,
                  onLongPress: onLongPress,
                ),
              ),
            ),
          ),
          PositionedDirectional(
            start: 0,
            end: 0,
            bottom: 0,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: IgnorePointer(
                    child: Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(6, 0, 6, 6),
                      child: Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: tokens.onImageScrim, fontSize: 14, height: 1.2),
                      ),
                    ),
                  ),
                ),
                if (action != null) action!,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// AniList's score and popularity on the cover, like MyAnimeList's score and members badge.
class _ScoreBadge extends StatelessWidget {
  final int? score;
  final int? popularity;

  const _ScoreBadge({this.score, this.popularity});

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    final soft = tokens.onImageScrim.withValues(alpha: 0.75);
    final text = TextStyle(color: tokens.onImageScrim, fontSize: 11, fontWeight: FontWeight.w500, height: 1.1);
    final score = this.score;
    final popularity = this.popularity;
    final showPopularity = popularity != null && popularity > 0;
    return DecoratedBox(
      decoration: BoxDecoration(color: tokens.imageScrim, borderRadius: BorderRadius.circular(AnilistHomeCard.radius)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (score != null) ...[
              Icon(Icons.sentiment_satisfied_alt_rounded, size: 12, color: anilistScoreRole(context, score).container),
              const SizedBox(width: 2),
              Text(AnilistMediaFormat.percent(score), style: text),
            ],
            if (score != null && showPopularity) const SizedBox(width: 6),
            if (showPopularity) ...[
              Icon(Icons.people_alt_outlined, size: 11, color: soft),
              const SizedBox(width: 2),
              Text(AnilistMediaFormat.compact(popularity), style: text),
            ],
          ],
        ),
      ),
    );
  }
}

/// A horizontal row of home cards with MyAnimeList's home row metrics: [cardHeight] tall with
/// 8 of padding, each card [cardWidth] wide plus its own 12 of side padding. Built lazily.
class AnilistHomeRow extends StatelessWidget {
  final int itemCount;
  final double cardWidth;
  final double cardHeight;
  final IndexedWidgetBuilder itemBuilder;

  const AnilistHomeRow({
    super.key,
    required this.itemCount,
    required this.cardWidth,
    required this.cardHeight,
    required this.itemBuilder,
  });

  /// A row of catalogue titles; a tap opens the AniList title page.
  factory AnilistHomeRow.media(
    List<AnilistMedia> items, {
    Key? key,
    required double cardWidth,
    required double cardHeight,
    String? Function(AnilistMedia media)? band,
  }) =>
      AnilistHomeRow(
        key: key,
        itemCount: items.length,
        cardWidth: cardWidth,
        cardHeight: cardHeight,
        itemBuilder: (context, i) => AnilistHomeCard.media(
          context,
          items[i],
          key: ValueKey('${items[i].category}:${items[i].id}'),
          band: band?.call(items[i]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Container(
      height: cardHeight,
      padding: const EdgeInsets.all(8),
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        itemCount: itemCount,
        itemExtent: cardWidth + 12,
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 4),
        itemBuilder: itemBuilder,
      ),
    );
  }
}

/// Placeholder of a home row while it loads (one shared shimmer).
class AnilistHomeRowSkeleton extends StatelessWidget {
  final double cardWidth;
  final double cardHeight;

  const AnilistHomeRowSkeleton({super.key, required this.cardWidth, required this.cardHeight});

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.surfaceContainerHighest;
    return ShimmerColor(
      Container(
        height: cardHeight,
        padding: const EdgeInsets.all(8),
        child: ListView.builder(
          scrollDirection: Axis.horizontal,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: 6,
          itemExtent: cardWidth + 12,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          itemBuilder: (_, __) => Padding(
            padding: const EdgeInsets.only(top: 4, left: 6, right: 6),
            child: DecoratedBox(
              decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(AnilistHomeCard.radius)),
            ),
          ),
        ),
      ),
    );
  }
}
