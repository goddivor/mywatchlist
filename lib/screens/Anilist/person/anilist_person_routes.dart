import 'package:flutter/material.dart';
import 'package:mywatchlist/screens/Anilist/person/anilist_full_cast_screen.dart';
import 'package:mywatchlist/utils/app_routes.dart';

export 'package:mywatchlist/pages/Anilist/anilist_character_page.dart' show openAnilistCharacter;
export 'package:mywatchlist/pages/Anilist/anilist_staff_page.dart' show openAnilistStaff;
export 'package:mywatchlist/pages/Anilist/anilist_studio_page.dart' show openAnilistStudio;

/// Opens every character of the AniList title [mediaId] with their voice actors in
/// [language] (a `StaffLanguage`); [title] shows under the page's title.
Future<void> openAnilistFullCast(
  BuildContext context, {
  required int mediaId,
  String? title,
  String language = 'JAPANESE',
  bool isAnime = true,
}) =>
    AppRoutes.push<void>(
      context,
      AnilistFullCastScreen(mediaId: mediaId, title: title, language: language, isAnime: isAnime),
    );

/// Opens every staff member of the AniList title [mediaId] (the same page as
/// [openAnilistFullCast], on its Staff chip).
Future<void> openAnilistFullStaff(BuildContext context, {required int mediaId, String? title, bool isAnime = true}) =>
    AppRoutes.push<void>(
      context,
      AnilistFullCastScreen(mediaId: mediaId, title: title, initialTab: 1, isAnime: isAnime),
    );
