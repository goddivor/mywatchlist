import 'package:flutter/material.dart';
import 'package:mywatchlist/generated/l10n.dart';

// Placeholder of the music foundation: the unit that owns this file replaces it.
class MusicNowPlayingScreen extends StatelessWidget {
  const MusicNowPlayingScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      Scaffold(appBar: AppBar(title: Text(S.current.Music_Title)), body: const SizedBox.shrink());
}
