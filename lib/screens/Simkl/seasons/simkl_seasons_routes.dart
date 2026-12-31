// Minimal stub: the seasons step (feat/simkl-seasons) replaces this file with the seasons list
// and the season page. Until then both open TMDB's season pages on the web.
import 'package:flutter/widgets.dart';
import 'package:mywatchlist/utils/web_launcher.dart' show launchWebView;

/// Opens every season of the TMDB show [tmdbTvId].
Future<void> openSimklSeasons(BuildContext context, int tmdbTvId, {int? simklId, String? title}) async =>
    launchWebView('https://www.themoviedb.org/tv/$tmdbTvId/seasons', context: context);

/// Opens the season [seasonNumber] of the TMDB show [tmdbTvId].
Future<void> openSimklSeason(BuildContext context, int tmdbTvId, int seasonNumber,
        {int? simklId, String? title}) async =>
    launchWebView('https://www.themoviedb.org/tv/$tmdbTvId/season/$seasonNumber', context: context);
