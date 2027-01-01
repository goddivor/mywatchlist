import 'package:flutter/material.dart';
import 'package:mywatchlist/generated/l10n.dart';
import 'package:mywatchlist/screens/Anilist/detail/sections/anilist_people_sections.dart'
    show AnilistCharacterRow, AnilistVoiceLanguageButton;
import 'package:mywatchlist/services/api/Anilist/anilist_media_detail.dart';
import 'package:mywatchlist/widgets/Anilist/media/anilist_media_lists.dart';

/// Every character of a title with its voice actors in the picked language, paged on.
class AnilistCharactersScreen extends StatefulWidget {
  final int mediaId;
  final String title;
  final String language;
  final bool isAnime;
  final AnilistMediaDetailService service;

  const AnilistCharactersScreen({
    super.key,
    required this.mediaId,
    required this.title,
    required this.language,
    required this.service,
    this.isAnime = true,
  });

  @override
  State<AnilistCharactersScreen> createState() => _AnilistCharactersScreenState();
}

class _AnilistCharactersScreenState extends State<AnilistCharactersScreen> {
  late String _language = widget.language;
  late AnilistPager<AnilistCastEdge> _pager = _newPager();

  AnilistPager<AnilistCastEdge> _newPager() => AnilistPager(
      (page) => widget.service.characters(widget.mediaId, page: page, language: _language));

  @override
  void dispose() {
    _pager.dispose();
    super.dispose();
  }

  void _setLanguage(String language) {
    final old = _pager;
    setState(() {
      _language = language;
      _pager = _newPager();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  @override
  Widget build(BuildContext context) => AnilistPagedScreen<AnilistCastEdge>(
        key: ValueKey(_language),
        title: S.current.Dh_Tab_Characters,
        pager: _pager,
        empty: S.current.Amp_No_Characters,
        actions: [
          if (widget.isAnime) AnilistVoiceLanguageButton(value: _language, onChanged: _setLanguage),
        ],
        itemBuilder: (context, e) => SizedBox(height: AnilistCharacterRow.height, child: AnilistCharacterRow(edge: e)),
      );
}
