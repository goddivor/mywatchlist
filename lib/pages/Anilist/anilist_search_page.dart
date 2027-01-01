import 'package:flutter/material.dart';
import 'package:mywatchlist/services/api/Anilist/anilist_discover_service.dart' show AnilistMediaQuery;
import 'package:mywatchlist/widgets/Anilist/anilist_browse_screen.dart';

/// The Search tab of the AniList app.
///
/// Placeholder of the AniList rework: the search unit replaces it with the MAL-style search
/// page (kinds, history, filters). The shell embeds it as is.
class AnilistSearchPage extends StatelessWidget {
  const AnilistSearchPage({super.key});

  @override
  Widget build(BuildContext context) => const AnilistBrowseScreen(
        title: '',
        query: AnilistMediaQuery(category: 'anime', sort: 'SEARCH_MATCH'),
        searchable: true,
      );
}
