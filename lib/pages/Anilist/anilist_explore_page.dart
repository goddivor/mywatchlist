import 'package:flutter/material.dart';
import 'package:mywatchlist/apps/anilist/anilist_top_bar.dart';
import 'package:mywatchlist/generated/l10n.dart';
import 'package:mywatchlist/services/api/Anilist/anilist_catalog.dart';
import 'package:mywatchlist/services/api/Anilist/anilist_discover_service.dart';
import 'package:mywatchlist/services/api/Anilist/anilist_explore_feed.dart';
import 'package:mywatchlist/services/api/Anilist/anilist_feeds_service.dart';
import 'package:mywatchlist/utils/app_routes.dart';
import 'package:mywatchlist/widgets/Anilist/anilist_chips.dart';
import 'package:mywatchlist/widgets/Anilist/calendar/anilist_calendar_page.dart';
import 'package:mywatchlist/widgets/Anilist/explore/anilist_explore_sections.dart';
import 'package:mywatchlist/widgets/Anilist/explore/anilist_explore_ui.dart';
import 'package:mywatchlist/widgets/Anilist/home/anilist_season_screen.dart';
import 'package:mywatchlist/widgets/Anilist/search/anilist_tag_explorer.dart';
import 'package:mywatchlist/widgets/Anilist/social/anilist_reviews_feed.dart';
import 'package:mywatchlist/widgets/common/category_toggle.dart';

/// What a strip of the Explore tab draws.
enum _Kind { media, reviews, recommendations, characters, staff }

/// One strip of the Explore tab: its alias in the request, title, kind and "view all".
class _Strip {
  final String alias;
  final String title;
  final _Kind kind;
  final VoidCallback? onViewAll;
  const _Strip(this.alias, this.title, this.kind, this.onViewAll);
}

/// The Explore tab of the AniList app, MyAnimeList's Explore page over AniList's data: the
/// Anime / Manga toggle, a random pick, the strips (trending, airing in the next 24 hours,
/// this and next season, top, popular, upcoming; manga: publishing and manhwa), the seasonal
/// picker, the genres and formats as picture cards (AniList banners, [AnilistCategoryPictures]),
/// the tag explorer, AniList's community (forum, reviews, recommendations, activity), the
/// latest reviews and recommendations and the most loved characters and staff.
///
/// Every strip of a category comes in one request kept ten minutes ([loadAnilistExplore]), the
/// card pictures in one more kept a day on the device. Searching lives in the search screen
/// (the app bar's search icon), as on MyAnimeList.
class AnilistExplorePage extends StatefulWidget {
  const AnilistExplorePage({
    super.key,
    this.service,
    this.catalog,
    this.pictures,
    this.embedded = false,
    this.now,
  });

  /// The AniList app's tab (no back button); a pushed page gets one.
  final bool embedded;

  /// Replaced in tests.
  final AnilistFeedsService? service;
  final AnilistCatalog? catalog;
  final AnilistCategoryPictures? pictures;
  final DateTime Function()? now;

  @override
  State<AnilistExplorePage> createState() => _AnilistExplorePageState();
}

class _AnilistExplorePageState extends State<AnilistExplorePage> {
  String _category = 'anime';
  final Map<String, Future<AnilistFeed>> _feeds = {};
  late final Future<(AnilistCatalogData, bool)> _catalog = _loadCatalog();
  Future<AnilistCategoryPicturesData?>? _pictures;
  final _scrolled = ValueNotifier<bool>(false);

  AnilistFeedsService get _service => widget.service ?? AnilistFeedsService.instance;
  DateTime _now() => (widget.now ?? DateTime.now)();

  @override
  void dispose() {
    _scrolled.dispose();
    super.dispose();
  }

  Future<AnilistFeed> _feed({bool force = false}) {
    if (force) _feeds.remove(_category);
    return _feeds.putIfAbsent(_category, () => loadAnilistExplore(_service, _category, force: force, now: _now()));
  }

  Future<(AnilistCatalogData, bool)> _loadCatalog() async {
    final adult = await _service.discover.adultAllowed().catchError((_) => false);
    final catalog = await (widget.catalog ?? AnilistCatalog.instance).load();
    return (catalog, adult);
  }

  Future<AnilistCategoryPicturesData?> _loadPictures(bool adult) =>
      _pictures ??= (widget.pictures ?? AnilistCategoryPictures.instance).load(adult: adult);

  bool _onScroll(ScrollNotification n) {
    if (n.depth == 0 && n.metrics.axis == Axis.vertical) _scrolled.value = n.metrics.extentBefore > 0;
    return false;
  }

  List<_Strip> _strips(BuildContext context) {
    final s = S.current;
    final c = _category;
    final manga = c == 'manga';
    final queries = anilistExploreQueries(c, _now());
    final (season, year) = AnilistDiscoverService.seasonOf(_now());
    final (next, nextYear) = AnilistFeedsService.nextSeason(season, year);
    _Strip media(String alias, String title, {VoidCallback? viewAll}) =>
        _Strip(alias, title, _Kind.media, viewAll ?? () => openAnilistBrowse(context, title, queries[alias]!));
    return [
      media(AnilistExploreStrips.trending, s.Al_Sec_Trending),
      if (!manga) ...[
        _Strip(AnilistExploreStrips.airing, s.Al_Sec_Airing_Soon, _Kind.media,
            () => AppRoutes.push<void>(context, const AnilistCalendarPage())),
        media(AnilistExploreStrips.season, s.Hw_Sec_Season(anilistSeasonLabel(season), '$year'),
            viewAll: () => openAnilistSeason(context, season: season, year: year)),
        media(AnilistExploreStrips.nextSeason, s.Hw_Sec_Season(anilistSeasonLabel(next), '$nextYear'),
            viewAll: () => openAnilistSeason(context, season: next, year: nextYear)),
      ] else
        media(AnilistExploreStrips.publishing, s.Al_Sec_Publishing),
      media(AnilistExploreStrips.top, manga ? s.Hw_Sec_Top_Manga : s.Hw_Sec_Top_Score),
      media(AnilistExploreStrips.popular, manga ? s.Hw_Sec_Popular_Manga : s.Hw_Sec_Popular),
      media(AnilistExploreStrips.upcoming, manga ? s.Alx_Sec_Upcoming_Manga : s.Hw_Sec_Upcoming),
      if (manga) media(AnilistExploreStrips.manhwa, s.Ahx_Sec_Manhwa),
    ];
  }

  List<_Strip> _communityStrips(BuildContext context) {
    final s = S.current;
    return [
      _Strip(AnilistExploreStrips.reviews, s.Ahx_Sec_Latest_Reviews, _Kind.reviews,
          () => openAnilistReviews(context, title: s.Ahx_Sec_Latest_Reviews)),
      _Strip(AnilistExploreStrips.recommendations, s.Ahx_Sec_Latest_Recommendations, _Kind.recommendations,
          () => openAnilistRecommendations(context, service: widget.service)),
      _Strip(AnilistExploreStrips.topCharacters, s.Ahx_Sec_Top_Characters, _Kind.characters,
          () => openAnilistSearch(context,
              kind: AnilistSearchKind.characters, browse: true, title: s.Ahx_Sec_Top_Characters)),
      _Strip(AnilistExploreStrips.topStaff, s.Ahx_Sec_Top_Staff, _Kind.staff,
          () => openAnilistSearch(context,
              kind: AnilistSearchKind.staff, browse: true, title: s.Ahx_Sec_Top_Staff)),
    ];
  }

  @override
  Widget build(BuildContext context) {
    Localizations.localeOf(context);
    final s = S.of(context);
    final category = _category;
    final feed = _feed();
    final canPop = !widget.embedded && (ModalRoute.of(context)?.impliesAppBarDismissal ?? false);
    final slivers = <Widget>[
      SliverAppBar(
        automaticallyImplyLeading: canPop,
        // Empty list does not suppress the automatic endDrawer button; a placeholder does.
        actions: const [SizedBox.shrink()],
        floating: true,
        snap: true,
        titleSpacing: canPop ? 0 : 16,
        toolbarHeight: kToolbarHeight,
        title: Row(
          children: [
            Expanded(child: Text(s.Explore_Title, style: Theme.of(context).textTheme.titleLarge)),
            const AnilistBarActions(),
          ],
        ),
      ),
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(kAnilistExplorePadding, 14, kAnilistExplorePadding, 14),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: CategoryToggle<String>(
              key: const ValueKey('alx-explore-toggle'),
              fontSize: 19,
              items: [
                CategoryToggleItem(value: 'anime', label: s.Explore_Anime),
                CategoryToggleItem(value: 'manga', label: s.Explore_Manga),
              ],
              selected: category,
              onSelected: (v) => setState(() => _category = v),
            ),
          ),
        ),
      ),
      SliverToBoxAdapter(
        key: const PageStorageKey('alx-explore-random'),
        child: AnilistRandomRow(category: category, service: _service.discover),
      ),
      for (final strip in _strips(context)) ..._strip(strip, feed),
      if (category == 'anime') ...[
        SliverToBoxAdapter(child: AnilistSectionHeader(title: s.Seasonal)),
        const SliverToBoxAdapter(child: AnilistSeasonPicker()),
      ],
      ..._categories(context, category),
      SliverToBoxAdapter(child: AnilistSectionHeader(title: s.Alx_Sec_Community)),
      SliverToBoxAdapter(child: AnilistCommunityBlock(category: category)),
      for (final strip in _communityStrips(context)) ..._strip(strip, feed),
      SliverToBoxAdapter(child: SizedBox(height: 96 + MediaQuery.paddingOf(context).bottom)),
    ];
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          NotificationListener<ScrollNotification>(
            onNotification: _onScroll,
            child: CustomScrollView(key: PageStorageKey('alx-explore-$category'), slivers: slivers),
          ),
          PositionedDirectional(top: 0, start: 0, end: 0, child: AnilistStatusBarScrim(scrolled: _scrolled)),
        ],
      ),
    );
  }

  List<Widget> _strip(_Strip strip, Future<AnilistFeed> feed) => [
        SliverToBoxAdapter(
          key: ValueKey('alx-explore-header-${strip.alias}'),
          child: AnilistSectionHeader(title: strip.title, onViewAll: strip.onViewAll),
        ),
        SliverToBoxAdapter(
          key: PageStorageKey('alx-explore-strip-$_category-${strip.alias}'),
          child: FutureBuilder<AnilistFeed>(
            future: feed,
            builder: (context, snapshot) => _body(strip, snapshot),
          ),
        ),
      ];

  Widget _body(_Strip strip, AsyncSnapshot<AnilistFeed> snapshot) {
    void retry() => setState(() => _feed(force: true));
    if (snapshot.hasError) return AnilistSectionNote(failed: true, onRetry: retry);
    final feed = snapshot.data;
    if (feed == null) {
      return switch (strip.kind) {
        _Kind.reviews => const AnilistStripSkeleton(
            itemWidth: AnilistReviewCard.cardWidth,
            itemHeight: AnilistReviewCard.cardHeight,
            height: AnilistReviewCard.cardHeight),
        _Kind.recommendations => const AnilistStripSkeleton(
            itemWidth: AnilistRecommendationCard.cardWidth,
            itemHeight: AnilistRecommendationCard.cardHeight,
            height: AnilistRecommendationCard.cardHeight),
        _Kind.characters || _Kind.staff => AnilistStripSkeleton(
            itemWidth: 110, itemHeight: 156, height: AnilistPersonTile.heightFor(context)),
        _Kind.media => const AnilistStripSkeleton(),
      };
    }
    Widget orNote<T>(List<T>? items, Widget Function(List<T> items) builder) {
      if (items == null || items.isEmpty) return AnilistSectionNote(failed: items == null, onRetry: retry);
      return builder(items);
    }

    return switch (strip.kind) {
      _Kind.media => orNote(
          strip.alias == AnilistExploreStrips.airing ? feed.airing(strip.alias) : feed.media(strip.alias),
          (items) => AnilistPosterStrip(items: items)),
      _Kind.reviews => orNote(
          feed.reviews(strip.alias),
          (items) => AnilistStrip(
                height: AnilistReviewCard.cardHeight,
                count: items.length,
                itemBuilder: (_, i) => AnilistReviewCard(review: items[i]),
              )),
      _Kind.recommendations => orNote(
          feed.recommendations(strip.alias),
          (items) => AnilistStrip(
                height: AnilistRecommendationCard.cardHeight,
                count: items.length,
                itemBuilder: (_, i) => AnilistRecommendationCard(item: items[i]),
              )),
      _Kind.characters => orNote(feed.people(strip.alias, isStaff: false), (items) => AnilistPeopleStrip(items: items)),
      _Kind.staff => orNote(feed.people(strip.alias, isStaff: true), (items) => AnilistPeopleStrip(items: items)),
    };
  }

  /// Genres and formats as picture cards, then the tag explorer.
  List<Widget> _categories(BuildContext context, String category) {
    final s = S.current;
    return [
      SliverToBoxAdapter(
        child: AnilistSectionHeader(
          title: s.Genres,
          onViewAll: () => showAnilistGenres(context, category: category),
        ),
      ),
      SliverToBoxAdapter(
        key: PageStorageKey('alx-explore-genres-$category'),
        child: FutureBuilder<(AnilistCatalogData, bool)>(
          future: _catalog,
          builder: (context, snapshot) {
            final data = snapshot.data;
            final genres = data == null ? AnilistDiscoverService.genres : data.$1.genresFor(adult: data.$2);
            if (data == null) return AnilistGenresRow(category: category, genres: genres);
            return FutureBuilder<AnilistCategoryPicturesData?>(
              future: _loadPictures(data.$2),
              builder: (context, pictures) =>
                  AnilistGenresRow(category: category, genres: genres, pictures: pictures.data),
            );
          },
        ),
      ),
      SliverToBoxAdapter(child: AnilistSectionHeader(title: s.Sxp_Formats)),
      SliverToBoxAdapter(
        key: PageStorageKey('alx-explore-formats-$category'),
        child: FutureBuilder<(AnilistCatalogData, bool)>(
          future: _catalog,
          builder: (context, snapshot) {
            final data = snapshot.data;
            if (data == null) return AnilistFormatsRow(category: category);
            return FutureBuilder<AnilistCategoryPicturesData?>(
              future: _loadPictures(data.$2),
              builder: (context, pictures) => AnilistFormatsRow(category: category, pictures: pictures.data),
            );
          },
        ),
      ),
      SliverToBoxAdapter(child: AnilistSectionHeader(title: s.Ahx_Entry_Tags)),
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: kAnilistExplorePadding),
          child: AnilistEntryCard(
            key: const ValueKey('alx-explore-tags'),
            icon: Icons.sell_outlined,
            title: s.Alx_Tags_Entry,
            caption: s.Alx_Tags_Caption,
            onTap: () => openAnilistTagExplorer(context, category: category),
          ),
        ),
      ),
    ];
  }
}
