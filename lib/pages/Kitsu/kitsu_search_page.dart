import 'package:flutter/material.dart';
import 'package:mywatchlist/pages/Kitsu/kitsu_browse_screen.dart';

/// The Kitsu search page.
///
/// Entry point of the search unit: until it lands, today's catalogue search.
class KitsuSearchPage extends StatelessWidget {
  const KitsuSearchPage({super.key});

  @override
  Widget build(BuildContext context) => KitsuBrowseScreen.search();
}
