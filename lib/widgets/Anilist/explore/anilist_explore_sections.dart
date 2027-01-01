import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:mywatchlist/generated/l10n.dart';
import 'package:mywatchlist/pages/Anilist/anilist_forum_page.dart';
import 'package:mywatchlist/pages/Anilist/anilist_review_page.dart' show openAnilistReview;
import 'package:mywatchlist/services/api/Anilist/anilist_catalog.dart';
import 'package:mywatchlist/services/api/Anilist/anilist_discover_service.dart';
import 'package:mywatchlist/services/api/Anilist/anilist_explore_feed.dart';
import 'package:mywatchlist/services/api/Anilist/anilist_feeds_service.dart';
import 'package:mywatchlist/services/api/Anilist/anilist_list_service.dart';
import 'package:mywatchlist/services/api/Anilist/anilist_media.dart';
import 'package:mywatchlist/services/api/Anilist/anilist_social_service.dart';
import 'package:mywatchlist/utils/app_routes.dart';
import 'package:mywatchlist/widgets/Anilist/anilist_chips.dart' show openAnilistBrowse;
import 'package:mywatchlist/widgets/Anilist/calendar/anilist_calendar_page.dart';
import 'package:mywatchlist/widgets/Anilist/explore/anilist_explore_ui.dart';
import 'package:mywatchlist/widgets/Anilist/home/anilist_season_screen.dart' show openAnilistSeason;
import 'package:mywatchlist/widgets/Anilist/search/anilist_labels.dart';
import 'package:mywatchlist/widgets/Anilist/social/anilist_activity_feed.dart';
import 'package:mywatchlist/widgets/Anilist/social/anilist_links.dart' show openAnilistTitle;
import 'package:mywatchlist/widgets/Anilist/social/anilist_reviews_feed.dart' show openAnilistReviews;
import 'package:mywatchlist/widgets/common/app_colors.dart';
import 'package:mywatchlist/widgets/common/app_image.dart';
import 'package:mywatchlist/widgets/common/custombutton.dart' show ShadowButton;
import 'package:mywatchlist/widgets/user/list/list_entry_view.dart' show ListEntryStatus;

IconData anilistGenreIcon(String genre) => switch (genre) {
      'Action' => Icons.sports_martial_arts_rounded,
      'Adventure' => Icons.explore_rounded,
      'Comedy' => Icons.sentiment_very_satisfied_rounded,
      'Drama' => Icons.theater_comedy_rounded,
      'Ecchi' || 'Hentai' => Icons.local_fire_department_rounded,
      'Fantasy' || 'Mahou Shoujo' => Icons.auto_awesome_rounded,
      'Horror' => Icons.nightlight_rounded,
      'Mecha' || 'Sci-Fi' => Icons.rocket_launch_rounded,
      'Music' => Icons.music_note_rounded,
      'Mystery' || 'Psychological' || 'Thriller' => Icons.search_rounded,
      'Romance' => Icons.favorite_rounded,
      'Slice of Life' => Icons.local_cafe_rounded,
      'Sports' => Icons.sports_soccer_rounded,
      'Supernatural' => Icons.visibility_rounded,
      _ => Icons.category_rounded,
    };

IconData anilistFormatIcon(String format) => switch (format) {
      'TV' || 'TV_SHORT' => Icons.tv_rounded,
      'MOVIE' => Icons.movie_rounded,
      'SPECIAL' => Icons.star_rounded,
      'OVA' => Icons.album_rounded,
      'ONA' => Icons.public_rounded,
      'MUSIC' => Icons.music_note_rounded,
      'NOVEL' => Icons.auto_stories_rounded,
      'ONE_SHOT' => Icons.looks_one_rounded,
      _ => Icons.menu_book_rounded,
    };

/// The genres of [category] as MyAnimeList's picture cards; each opens its titles by
/// popularity. [pictures] gives the card pictures (AniList banners), null while they load.
class AnilistGenresRow extends StatelessWidget {
  final String category;
  final List<String> genres;
  final AnilistCategoryPicturesData? pictures;

  const AnilistGenresRow({super.key, required this.category, required this.genres, this.pictures});

  @override
  Widget build(BuildContext context) {
    return AnilistStrip(
      height: AnilistPictureCard.cardHeight,
      count: genres.length,
      itemBuilder: (context, i) {
        final g = genres[i];
        return AnilistPictureCard(
          key: ValueKey('alx-genre-$g'),
          imageUrl: pictures?.genre(category, g),
          icon: anilistGenreIcon(g),
          label: g,
          onTap: () => openAnilistBrowse(
            context,
            g,
            AnilistMediaQuery(category: category, sort: 'POPULARITY_DESC', genre: g),
          ),
        );
      },
    );
  }
}

/// The formats of [category] (TV, movie… or manga, light novel, one shot) as picture cards;
/// each opens its titles by popularity.
class AnilistFormatsRow extends StatelessWidget {
  final String category;
  final AnilistCategoryPicturesData? pictures;

  const AnilistFormatsRow({super.key, required this.category, this.pictures});

  @override
  Widget build(BuildContext context) {
    final formats = AnilistFilterValues.formatsFor(category);
    return AnilistStrip(
      height: AnilistPictureCard.cardHeight,
      count: formats.length,
      itemBuilder: (context, i) {
        final f = formats[i];
        final label = AnilistLabels.format(f);
        return AnilistPictureCard(
          key: ValueKey('alx-format-$f'),
          imageUrl: pictures?.format(category, f),
          icon: anilistFormatIcon(f),
          label: label,
          onTap: () => openAnilistBrowse(
            context,
            label,
            AnilistMediaQuery(category: category, sort: 'POPULARITY_DESC', formats: [f]),
          ),
        );
      },
    );
  }
}

/// The seasonal picker of MyAnimeList's Explore: a row of years, the four seasons under it,
/// then "Search by season" (the AniList season page) and "Weekly anime" (the AniList
/// calendar).
class AnilistSeasonPicker extends StatefulWidget {
  const AnilistSeasonPicker({super.key, this.now});

  final DateTime Function()? now;

  @override
  State<AnilistSeasonPicker> createState() => _AnilistSeasonPickerState();
}

class _AnilistSeasonPickerState extends State<AnilistSeasonPicker> {
  late final (String, int) _current = AnilistDiscoverService.seasonOf((widget.now ?? DateTime.now)());
  late int _year = _current.$2;
  late String _season = _current.$1;
  late final List<int> _years = [
    for (var y = _current.$2 + 1; y >= AnilistFilterValues.firstYear; y--) y,
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget chip(String label, bool selected, VoidCallback onTap, Key key) => Padding(
          padding: const EdgeInsetsDirectional.only(end: 8),
          child: ChoiceChip(
            key: key,
            label: Text(label),
            selected: selected,
            showCheckmark: false,
            onSelected: (_) => onTap(),
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 48,
          child: ListView.builder(
            key: const PageStorageKey('alx-season-years'),
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: kAnilistExplorePadding),
            itemCount: _years.length,
            itemBuilder: (_, i) => Center(
              child: chip('${_years[i]}', _years[i] == _year, () => setState(() => _year = _years[i]),
                  ValueKey('alx-year-${_years[i]}')),
            ),
          ),
        ),
        const SizedBox(height: 4),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: kAnilistExplorePadding),
          child: Row(
            children: [
              for (final s in AnilistFilterValues.seasons)
                chip(AnilistLabels.season(s), s == _season, () => setState(() => _season = s),
                    ValueKey('alx-season-$s')),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: kAnilistExplorePadding),
          child: OverflowBar(
            alignment: MainAxisAlignment.spaceEvenly,
            overflowAlignment: OverflowBarAlignment.center,
            overflowSpacing: 8,
            children: [
              ShadowButton(
                onPressed: () => openAnilistSeason(context, season: _season, year: _year),
                child: Text(S.current.Search_By_Season, style: theme.textTheme.labelLarge),
              ),
              ShadowButton(
                onPressed: () => AppRoutes.push<void>(context, const AnilistCalendarPage()),
                child: Text(S.current.WeeklyAnime, style: theme.textTheme.labelLarge),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// AniList's community: the forum, the reviews, the recommendations and the activity feed.
class AnilistCommunityBlock extends StatelessWidget {
  final String category;

  const AnilistCommunityBlock({super.key, required this.category});

  @override
  Widget build(BuildContext context) {
    final s = S.current;
    final entries = [
      (
        Icons.forum_outlined,
        s.Hw_Tab_Forum,
        () => AppRoutes.push<void>(context, const AnilistForumPage(standalone: true)),
        'alx-community-forum'
      ),
      (Icons.rate_review_outlined, s.Reviews, () => openAnilistReviews(context), 'alx-community-reviews'),
      (
        Icons.recommend_outlined,
        s.Recommendations,
        () => openAnilistRecommendations(context),
        'alx-community-recommendations'
      ),
      (Icons.dynamic_feed_outlined, s.Als_Activity, () => openAnilistActivityFeed(context), 'alx-community-activity'),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: kAnilistExplorePadding),
      child: LayoutBuilder(builder: (context, constraints) {
        final half = (constraints.maxWidth - 10) / 2;
        final width = half >= 150 ? half : constraints.maxWidth;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final (icon, title, onTap, key) in entries)
              SizedBox(
                width: width,
                child: AnilistEntryCard(key: ValueKey(key), icon: icon, title: title, onTap: onTap),
              ),
          ],
        );
      }),
    );
  }
}

/// Opens AniList's global activity feed (list updates and statuses of everyone).
Future<void> openAnilistActivityFeed(BuildContext context) => AppRoutes.push<void>(
      context,
      Scaffold(
        appBar: AppBar(title: Text(S.current.Als_Activity)),
        body: const AnilistActivityFeed(),
      ),
    );

/// Opens the latest recommendations of AniList's users, page by page.
Future<void> openAnilistRecommendations(BuildContext context, {AnilistFeedsService? service}) =>
    AppRoutes.push<void>(context, AnilistRecommendationsPage(service: service));

/// A recommendation as MyAnimeList's card: the two covers side by side (liked → recommended),
/// their titles and the votes.
class AnilistRecommendationCard extends StatelessWidget {
  final AnilistRecommendationPair item;
  final double width;

  const AnilistRecommendationCard({super.key, required this.item, this.width = cardWidth});

  static const double cardWidth = 280;
  static const double cardHeight = 236;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final from = item.from;
    Widget side({required String? cover, required String title, required VoidCallback? onTap}) => Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: onTap,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: AppImage(
                    url: cover,
                    borderRadius: BorderRadius.circular(10),
                    placeholderColor: scheme.surfaceContainerHighest,
                  ),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  height: MediaQuery.textScalerOf(context).scale(34),
                  child: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall),
                ),
              ],
            ),
          ),
        );
    return SizedBox(
      width: width,
      height: cardHeight,
      child: Material(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            children: [
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    side(
                      cover: from?.coverUrl,
                      title: from?.title ?? '',
                      onTap: from == null
                          ? null
                          : () => openAnilistTitle(context, category: from.category, id: from.id, title: from.title),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Center(child: Icon(Icons.arrow_forward_rounded, size: 18, color: scheme.onSurfaceVariant)),
                    ),
                    side(
                      cover: item.to.coverUrl,
                      title: item.to.title,
                      onTap: () => openAnilistExploreMedia(context, item.to),
                    ),
                  ],
                ),
              ),
              if (item.rating != 0) ...[
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(Icons.thumb_up_alt_outlined, size: 14, color: scheme.onSurfaceVariant),
                    const SizedBox(width: 4),
                    Text(
                      S.current.Ahx_Votes(item.rating),
                      style: theme.textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// A review as MyAnimeList's review card: the cover, the title, the summary, the score and
/// the reviewer.
class AnilistReviewCard extends StatelessWidget {
  final AnilistReview review;
  final double width;

  const AnilistReviewCard({super.key, required this.review, this.width = cardWidth});

  static const double cardWidth = 290;
  static const double cardHeight = 176;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final media = review.media;
    return SizedBox(
      width: width,
      height: cardHeight,
      child: Material(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => openAnilistReview(context, review.id, initial: review),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppImage(
                  url: media?.coverUrl,
                  width: 100,
                  borderRadius: BorderRadius.circular(10),
                  placeholderColor: scheme.surfaceContainerHighest,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(media?.title ?? '', maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleSmall),
                      const SizedBox(height: 4),
                      Expanded(
                        child: Text(
                          review.summary,
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ),
                      Row(
                        children: [
                          if (review.score > 0) ...[
                            Icon(Icons.star_rounded, size: 16, color: AppColors.of(context).score.color),
                            const SizedBox(width: 2),
                            Text('${review.score}', style: theme.textTheme.labelMedium),
                            const SizedBox(width: 8),
                          ],
                          Expanded(
                            child: Text(
                              review.user?.name ?? '',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The latest recommendations of everyone, page by page (AniList's `Page.recommendations`).
class AnilistRecommendationsPage extends StatefulWidget {
  final AnilistFeedsService? service;

  const AnilistRecommendationsPage({super.key, this.service});

  @override
  State<AnilistRecommendationsPage> createState() => _AnilistRecommendationsPageState();
}

class _AnilistRecommendationsPageState extends State<AnilistRecommendationsPage> {
  final List<AnilistRecommendationPair> _items = [];
  int _page = 0;
  bool _hasNext = true;
  bool _loading = false;
  bool _failed = false;

  AnilistFeedsService get _service => widget.service ?? AnilistFeedsService.instance;

  @override
  void initState() {
    super.initState();
    _more();
  }

  Future<void> _more() async {
    if (_loading || !_hasNext) return;
    setState(() {
      _loading = true;
      _failed = false;
    });
    final next = _page + 1;
    try {
      final feed = await _service.load(
        'alx-recommendations|$next',
        {
          'r': 'Page(page: $next, perPage: 30) { pageInfo { hasNextPage } recommendations(sort: [ID_DESC]) '
              '{ id rating media { ${AnilistMediaRef.fields} } mediaRecommendation { ${AnilistMedia.fields} } } }',
        },
      );
      final rows = feed.recommendations('r');
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (rows == null) {
          _failed = true;
          return;
        }
        final seen = {for (final r in _items) r.id};
        _items.addAll(rows.where((r) => seen.add(r.id)));
        _page = next;
        _hasNext = feed.hasNext('r') && rows.isNotEmpty;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _failed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(S.of(context).Recommendations)),
      body: NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (n.metrics.extentAfter < 600 && !_failed) _more();
          return false;
        },
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.all(kAnilistExplorePadding),
              sliver: SliverGrid.builder(
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 420,
                  mainAxisExtent: AnilistRecommendationCard.cardHeight,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                ),
                itemCount: _items.length,
                itemBuilder: (_, i) => AnilistRecommendationCard(item: _items[i], width: double.infinity),
              ),
            ),
            SliverToBoxAdapter(
              child: _loading
                  ? const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
                  : _failed
                      ? AnilistSectionNote(failed: true, onRetry: _more)
                      : (_items.isEmpty ? const AnilistSectionNote(failed: false) : const SizedBox(height: 24)),
            ),
          ],
        ),
      ),
    );
  }
}

/// Where a random pick comes from.
enum AnilistRandomSource {
  /// Any of AniList's 2 000 most popular titles.
  anywhere,

  /// The user's Watching (Reading) list.
  current,

  /// The user's Planning list.
  planned,

  /// The user's Paused list.
  onHold;

  ListEntryStatus? get status => switch (this) {
        anywhere => null,
        current => ListEntryStatus.current,
        planned => ListEntryStatus.planned,
        onHold => ListEntryStatus.onHold,
      };

  String label(String category) {
    final s = S.current;
    final anime = category != 'manga';
    return switch (this) {
      anywhere => s.Random,
      current => anime ? s.Als_List_Watching : s.Als_List_Reading,
      planned => s.Als_List_Planning,
      onHold => s.Als_List_Paused,
    };
  }
}

/// MyAnimeList's row of "surprise me" buttons over AniList: any popular title, then one of
/// the user's Watching, Planning and Paused lists (signed in).
class AnilistRandomRow extends StatelessWidget {
  final String category;
  final AnilistDiscoverService? service;
  final AnilistListService? lists;

  const AnilistRandomRow({super.key, required this.category, this.service, this.lists});

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.of(context);
    final signedIn = (service ?? AnilistDiscoverService.instance).signedIn;
    final sources = signedIn ? AnilistRandomSource.values : const [AnilistRandomSource.anywhere];
    Widget button(AnilistRandomSource source) {
      final (icon, color) = switch (source) {
        AnilistRandomSource.anywhere => (Icons.shuffle_rounded, tokens.success.color),
        AnilistRandomSource.current => (Icons.play_circle_outline_rounded, tokens.score.color),
        AnilistRandomSource.planned => (Icons.history_rounded, tokens.planned.color),
        AnilistRandomSource.onHold => (Icons.pause_circle_outline_rounded, tokens.onHold.color),
      };
      return ShadowButton(
        key: ValueKey('alx-random-${source.name}'),
        onPressed: () => pickAnilistRandom(context, category, source, service: service, lists: lists),
        elevation: 2,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 26, color: color),
            const SizedBox(width: 10),
            Text(source.label(category), style: const TextStyle(fontSize: 13)),
          ],
        ),
      );
    }

    return Center(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: kAnilistExplorePadding, vertical: 3),
        child: Row(
          children: [
            for (var i = 0; i < sources.length; i++) ...[
              if (i > 0) const SizedBox(width: 10),
              button(sources[i]),
            ],
          ],
        ),
      ),
    );
  }
}

/// Picks a random AniList title of [category] from [source] and opens it, with a progress
/// dialog while the pool loads and a message when it fails or is empty.
Future<void> pickAnilistRandom(
  BuildContext context,
  String category,
  AnilistRandomSource source, {
  AnilistDiscoverService? service,
  AnilistListService? lists,
  math.Random? random,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context, rootNavigator: true);
  final label = source.label(category);
  final text = source == AnilistRandomSource.anywhere ? S.current.Sxp_Picking_Random : S.current.Explore_Picking_From(label);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    useRootNavigator: true,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(
          children: [
            const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 3)),
            const SizedBox(width: 20),
            Expanded(child: Text(text)),
          ],
        ),
      ),
    ),
  );
  ({int id, String title, String? cover})? picked;
  String? error;
  final r = random ?? math.Random();
  try {
    final status = source.status;
    if (status == null) {
      final m = await anilistRandomTitle(service ?? AnilistDiscoverService.instance, category, random: r);
      if (m == null) {
        error = S.current.Couldnt_connect_network;
      } else {
        picked = (id: m.id, title: m.title, cover: m.coverUrl);
      }
    } else {
      final entries = await (lists ?? AnilistListService.instance).all(category);
      final pool = [
        for (final e in entries)
          if (e.status == status) e,
      ];
      if (pool.isEmpty) {
        error = S.current.Explore_Nothing_In_List(label);
      } else {
        final e = pool[r.nextInt(pool.length)];
        picked = (id: e.id, title: e.title, cover: e.imageUrl);
      }
    }
  } catch (_) {
    error = S.current.Couldnt_connect_network;
  }
  navigator.pop();
  if (!context.mounted) return;
  if (picked != null) {
    await openAnilistTitle(context, category: category, id: picked.id, title: picked.title, coverUrl: picked.cover);
  } else if (error != null) {
    messenger.showSnackBar(SnackBar(content: Text(error), behavior: SnackBarBehavior.floating));
  }
}
