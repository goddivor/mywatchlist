import 'package:flutter/material.dart';
import 'package:mywatchlist/generated/l10n.dart';

// Placeholder of the music foundation: the unit that owns this file replaces it.
class MusicAnimeScreen extends StatelessWidget {
  const MusicAnimeScreen({super.key, this.slug, this.site, this.id, this.title});

  final String? slug;
  final String? site;
  final int? id;
  final String? title;
  @override
  Widget build(BuildContext context) =>
      Scaffold(appBar: AppBar(title: Text(S.current.Music_Title)), body: const SizedBox.shrink());
}
