import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mywatchlist/generated/l10n.dart';
import 'package:mywatchlist/services/api/Anilist/anilist_discover_service.dart';
import 'package:mywatchlist/services/api/Anilist/anilist_explore_feed.dart';
import 'package:mywatchlist/services/api/Anilist/anilist_feeds_service.dart';
import 'package:mywatchlist/services/api/Anilist/anilist_media.dart';
import 'package:mywatchlist/widgets/Anilist/explore/anilist_explore_ui.dart';
import 'package:mywatchlist/widgets/Anilist/search/anilist_result_tiles.dart';
import 'package:mywatchlist/widgets/Anilist/search/anilist_search_history.dart';
import 'package:mywatchlist/widgets/common/app_image.dart';

/// What the autocomplete knows right now: the first titles (or people) matching [query].
@immutable
class AnilistSuggestions {
  final String query;
  final List<AnilistSearchMedia> items;
  final List<AnilistSearchHit> hits;
  final bool loading;

  const AnilistSuggestions({this.query = '', this.items = const [], this.hits = const [], this.loading = false});

  static const idle = AnilistSuggestions();

  bool get isActive => query.isNotEmpty;
  bool get isEmpty => items.isEmpty && hits.isEmpty;
}

/// The search screen before a search, MyAnimeList's: the autocomplete while typing, the recent
/// searches, the recently opened titles, then AniList's browse rows for [kind] (one request,
/// [loadAnilistSearchBrowse]): the popular tags and the genres of titles, today's birthdays,
/// the most loved characters, staff and studios.
class AnilistSearchHomeView extends StatelessWidget {
  final AnilistSearchHistory history;
  final ValueListenable<AnilistSuggestions> suggestions;
  final AnilistSearchKind kind;
  final Future<AnilistFeed>? browse;
  final List<String> genres;

  /// Runs [query] as typed (a past search, "Search for").
  final ValueChanged<String> onQuery;

  /// A title was picked (suggestion or recent).
  final void Function(AnilistMedia media) onOpen;

  /// Shows every result of [kind] without a text (a row's "view all").
  final ValueChanged<AnilistSearchKind> onBrowse;

  /// A genre chip: the titles of that genre.
  final ValueChanged<String> onGenre;

  /// A tag chip: the titles of that tag.
  final ValueChanged<String> onTag;

  /// Loads the browse rows again after a failure.
  final VoidCallback onRetry;

  const AnilistSearchHomeView({
    super.key,
    required this.history,
    required this.suggestions,
    required this.kind,
    required this.browse,
    required this.genres,
    required this.onQuery,
    required this.onOpen,
    required this.onBrowse,
    required this.onGenre,
    required this.onTag,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final category = kind == AnilistSearchKind.manga ? 'manga' : 'anime';
    return CustomScrollView(
      key: PageStorageKey('alx-search-home-${kind.name}'),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        _SuggestionsSliver(suggestions: suggestions, onQuery: onQuery, onOpen: onOpen),
        _QueriesSliver(history: history, onQuery: onQuery),
        if (kind.isMedia) _RecentSliver(history: history, category: category, onOpen: onOpen),
        if (kind.isMedia && genres.isNotEmpty) ...[
          _Header.sliver(S.current.Genres),
          SliverToBoxAdapter(child: _ChipsRow(values: genres, onTap: onGenre, keyPrefix: 'alx-home-genre')),
        ],
        if (kind != AnilistSearchKind.users && browse != null)
          SliverToBoxAdapter(
            child: FutureBuilder<AnilistFeed>(
              future: browse,
              builder: (context, snapshot) {
                if (snapshot.hasError) return AnilistSectionNote(failed: true, onRetry: onRetry);
                final feed = snapshot.data;
                if (feed == null) return const SizedBox(height: 120);
                return _BrowseRows(feed: feed, kind: kind, onBrowse: onBrowse, onTag: onTag);
              },
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 96)),
      ],
    );
  }
}

/// The browse rows of [kind] read from [feed].
class _BrowseRows extends StatelessWidget {
  final AnilistFeed feed;
  final AnilistSearchKind kind;
  final ValueChanged<AnilistSearchKind> onBrowse;
  final ValueChanged<String> onTag;

  const _BrowseRows({required this.feed, required this.kind, required this.onBrowse, required this.onTag});

  @override
  Widget build(BuildContext context) {
    final s = S.current;
    final media = kind.isMedia;
    final children = <Widget>[];
    void people(String alias, String title, {required bool staff, AnilistSearchKind? viewAll}) {
      final items = feed.people(alias, isStaff: staff);
      if (items == null || items.isEmpty) return;
      children
        ..add(AnilistSectionHeader(title: title, onViewAll: viewAll == null ? null : () => onBrowse(viewAll)))
        ..add(AnilistPeopleStrip(key: PageStorageKey('alx-home-$alias'), items: items));
    }

    if (media) {
      final tags = anilistTopTags(
          feed, kind == AnilistSearchKind.manga ? AnilistSearchBrowseRows.tagsManga : AnilistSearchBrowseRows.tagsAnime);
      if (tags != null && tags.isNotEmpty) {
        children
          ..add(_Header(s.Alx_Top_Tags))
          ..add(_ChipsRow(values: tags, onTap: onTag, keyPrefix: 'alx-home-tag'));
      }
    }
    if (media || kind == AnilistSearchKind.characters) {
      people(AnilistSearchBrowseRows.birthdayCharacters, s.Alx_Birthdays_Characters, staff: false);
      people(AnilistSearchBrowseRows.topCharacters, s.Ahx_Sec_Top_Characters,
          staff: false, viewAll: AnilistSearchKind.characters);
    }
    if (media || kind == AnilistSearchKind.staff) {
      people(AnilistSearchBrowseRows.birthdayStaff, s.Alx_Birthdays_Staff, staff: true);
      people(AnilistSearchBrowseRows.topStaff, s.Ahx_Sec_Top_Staff, staff: true, viewAll: AnilistSearchKind.staff);
    }
    if (kind == AnilistSearchKind.studios) {
      final studios = anilistStudioHits(feed, AnilistSearchBrowseRows.topStudios);
      if (studios != null && studios.isNotEmpty) {
        children.add(AnilistSectionHeader(
          title: s.Alx_Top_Studios,
          onViewAll: () => onBrowse(AnilistSearchKind.studios),
        ));
        for (final h in studios.take(10)) {
          children.add(AnilistHitRow(key: ValueKey('alx-home-studio-${h.id}'), hit: h));
        }
      }
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
  }
}

class _Header extends StatelessWidget {
  final String title;
  final VoidCallback? onClear;

  const _Header(this.title, {this.onClear});

  static Widget sliver(String title, {VoidCallback? onClear}) =>
      SliverToBoxAdapter(child: _Header(title, onClear: onClear));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(kAnilistExplorePadding, 24, kAnilistExplorePadding, 8),
      child: Row(
        children: [
          Expanded(child: Text(title, style: theme.textTheme.titleLarge)),
          if (onClear != null)
            TextButton(
              onPressed: onClear,
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(S.current.Srch_Clear),
            ),
        ],
      ),
    );
  }
}

/// A horizontal row of chips (genres, tags).
class _ChipsRow extends StatelessWidget {
  final List<String> values;
  final ValueChanged<String> onTap;
  final String keyPrefix;

  const _ChipsRow({required this.values, required this.onTap, required this.keyPrefix});

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 44,
        child: ListView.separated(
          key: PageStorageKey(keyPrefix),
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: kAnilistExplorePadding),
          itemCount: values.length,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (_, i) => Center(
            child: ActionChip(
              key: ValueKey('$keyPrefix-${values[i]}'),
              label: Text(values[i]),
              onPressed: () => onTap(values[i]),
            ),
          ),
        ),
      );
}

class _SuggestionsSliver extends StatelessWidget {
  final ValueListenable<AnilistSuggestions> suggestions;
  final ValueChanged<String> onQuery;
  final void Function(AnilistMedia media) onOpen;

  const _SuggestionsSliver({required this.suggestions, required this.onQuery, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AnilistSuggestions>(
      valueListenable: suggestions,
      builder: (context, state, _) {
        if (!state.isActive) return const SliverToBoxAdapter(child: SizedBox.shrink());
        final theme = Theme.of(context);
        return SliverMainAxisGroup(
          slivers: [
            _Header.sliver(S.current.Srch_Suggestions),
            SliverToBoxAdapter(
              child: ListTile(
                key: const ValueKey('alx-search-for'),
                dense: true,
                leading: const Icon(Icons.search_rounded),
                title: Text(S.current.Srch_Search_For(state.query)),
                trailing: state.loading
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : null,
                onTap: () => onQuery(state.query),
              ),
            ),
            SliverList.builder(
              itemCount: state.items.length,
              itemBuilder: (context, i) => _SuggestionTile(item: state.items[i], onOpen: onOpen),
            ),
            SliverFixedExtentList.builder(
              itemExtent: AnilistHitRow.height,
              itemCount: state.hits.length,
              itemBuilder: (context, i) => AnilistHitRow(hit: state.hits[i]),
            ),
            if (!state.loading && state.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Text(
                    S.current.Srch_No_Suggestions,
                    style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _SuggestionTile extends StatelessWidget {
  final AnilistSearchMedia item;
  final void Function(AnilistMedia media) onOpen;

  const _SuggestionTile({required this.item, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final m = item.media;
    return InkWell(
      key: ValueKey('alx-suggestion-${m.id}'),
      onTap: () => onOpen(m),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        child: Row(
          children: [
            AppImage(
              url: m.coverUrl,
              width: 40,
              height: 56,
              borderRadius: BorderRadius.circular(6),
              placeholderColor: theme.colorScheme.surfaceContainerHigh,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(m.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleSmall),
                  const SizedBox(height: 2),
                  Text(
                    anilistTypeLine(item),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            if (item.score != null) ...[
              const SizedBox(width: 8),
              AnilistScoreLabel(score: item.score!),
            ],
          ],
        ),
      ),
    );
  }
}

class _QueriesSliver extends StatelessWidget {
  final AnilistSearchHistory history;
  final ValueChanged<String> onQuery;

  const _QueriesSliver({required this.history, required this.onQuery});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<String>>(
      valueListenable: history.queries,
      builder: (context, queries, _) {
        if (queries.isEmpty) return const SliverToBoxAdapter(child: SizedBox.shrink());
        final muted = Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5);
        return SliverMainAxisGroup(
          slivers: [
            _Header.sliver(S.current.Srch_History, onClear: history.clearQueries),
            SliverList.builder(
              itemCount: queries.length,
              itemBuilder: (context, i) {
                final query = queries[i];
                return ListTile(
                  key: ValueKey('alx-history-$query'),
                  dense: true,
                  leading: Icon(Icons.history_rounded, size: 20, color: muted),
                  title: Text(query),
                  trailing: IconButton(
                    tooltip: S.current.Srch_Remove,
                    icon: Icon(Icons.close_rounded, size: 18, color: muted),
                    onPressed: () => history.removeQuery(query),
                  ),
                  onTap: () => onQuery(query),
                );
              },
            ),
          ],
        );
      },
    );
  }
}

class _RecentSliver extends StatelessWidget {
  final AnilistSearchHistory history;
  final String category;
  final void Function(AnilistMedia media) onOpen;

  const _RecentSliver({required this.history, required this.category, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<AnilistMedia>>(
      valueListenable: history.recent,
      builder: (context, all, _) {
        final items = [
          for (final m in all)
            if (m.category == category) m,
        ];
        if (items.isEmpty) return const SliverToBoxAdapter(child: SizedBox.shrink());
        final scheme = Theme.of(context).colorScheme;
        return SliverMainAxisGroup(
          slivers: [
            _Header.sliver(
              category == 'manga' ? S.current.Srch_Recent_Manga : S.current.Srch_Recent_Anime,
              onClear: history.clearRecent,
            ),
            SliverToBoxAdapter(
              child: AnilistStrip(
                height: AnilistPosterCard.heightFor(context),
                count: items.length,
                itemBuilder: (context, i) {
                  final m = items[i];
                  return Stack(
                    children: [
                      AnilistPosterCard(key: ValueKey('alx-recent-${m.id}'), media: m, onTap: () => onOpen(m)),
                      PositionedDirectional(
                        top: 2,
                        end: 2,
                        child: Material(
                          color: scheme.surface.withValues(alpha: 0.8),
                          shape: const CircleBorder(),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: () => history.removeRecent(m.id),
                            child: Padding(
                              padding: const EdgeInsets.all(3),
                              child: Icon(Icons.close_rounded, size: 16, semanticLabel: S.current.Srch_Remove),
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}
