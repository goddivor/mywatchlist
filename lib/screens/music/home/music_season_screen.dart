import 'package:flutter/material.dart';
import 'package:mywatchlist/generated/l10n.dart';

// Placeholder of the music foundation: the unit that owns this file replaces it.
class MusicSeasonScreen extends StatelessWidget {
  const MusicSeasonScreen({super.key, this.year, this.season});

  final int? year;
  final String? season;
  @override
  Widget build(BuildContext context) =>
      Scaffold(appBar: AppBar(title: Text(S.current.Music_Title)), body: const SizedBox.shrink());
}
