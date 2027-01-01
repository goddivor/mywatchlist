import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mywatchlist/generated/l10n.dart';
import 'package:mywatchlist/pages/Simkl/simkl_home_settings_page.dart';
import 'package:mywatchlist/services/api/SimKl/simkl_title_language.dart';
import 'package:mywatchlist/user/Simkl/simkl_quick_add.dart';
import 'package:mywatchlist/user/accounts/account_bloc.dart';
import 'package:mywatchlist/user/user_simkl_v2.dart';
import 'package:mywatchlist/utils/app_routes.dart';
import 'package:mywatchlist/utils/web_launcher.dart' show launchWebView;
import 'package:mywatchlist/widgets/Simkl/simkl_start_tab.dart';
import 'package:mywatchlist/widgets/common/tracker_youtube_player.dart';
import 'package:mywatchlist/constants/constants.dart' show AccountType;
import 'package:mywatchlist/widgets/common/tracker_add_status.dart';
import 'package:mywatchlist/widgets/common/avatar_widget.dart';
import 'package:mywatchlist/widgets/common/select/select.dart';

/// The settings of the Simkl app: the Simkl account and what Simkl itself keeps (title
/// language, notifications and the rest of the account on simkl.com), the tab the app opens on
/// (Simkl's own start page; MyAnimeList's is not read), Simkl's own home sections, then the settings of MyWatchList as a whole (theme, language, notifications,
/// backup, storage, about). MyAnimeList's own settings (its home layout, anime and manga
/// pages, dubs, data sources) are not here.
class SimklSettingsPage extends StatelessWidget {
  const SimklSettingsPage({super.key});

  static const String simklSettingsUrl = 'https://simkl.com/settings/';

  /// The MyWatchList pages that apply whatever the tracker.
  static const List<SettingsSection> appSections = [
    SettingsSection.theme,
    SettingsSection.language,
    SettingsSection.notifications,
    SettingsSection.listPreferences,
    SettingsSection.backup,
    SettingsSection.storage,
    SettingsSection.about,
  ];

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final theme = Theme.of(context);
    final image = context.select<AccountBloc, String?>(
      (bloc) => bloc.state is AccountLoaded ? (bloc.state as AccountLoaded).profileImageUrl : null,
    );
    final name = UserSimklV2.instance.username;
    Widget header(String text) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 6),
          child: Text(text, style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.primary)),
        );
    return Scaffold(
      appBar: AppBar(title: Text(s.Skm_Settings_Title)),
      body: ListView(
        children: [
          ListTile(
            leading: AvatarWidget(
              url: image,
              isNetworkImage: image != null,
              height: 44,
              width: 44,
            ),
            title: Text(name ?? 'Simkl'),
            subtitle: Text(s.Skm_Settings_Account),
            trailing: const Icon(Icons.swap_horiz_rounded),
            onTap: () => AppRoutes.openManageAccounts(context),
          ),
          header('Simkl'),
          ValueListenableBuilder<SimklTab>(
            valueListenable: SimklStartTab.instance,
            builder: (context, tab, _) => ListTile(
              key: const ValueKey('simkl-start-tab'),
              leading: Icon(simklTabIcon(tab)),
              title: Text(s.Prefs_Startup),
              subtitle: Text(simklTabLabel(tab)),
              onTap: () async {
                final picked = await showDialog<SimklTab>(
                  context: context,
                  builder: (context) => SimpleDialog(
                    title: Text(s.Prefs_Startup),
                    children: [
                      for (final t in SimklTab.values)
                        ListTile(
                          leading: Icon(simklTabIcon(t)),
                          title: Text(simklTabLabel(t)),
                          trailing: t == tab ? const Icon(Icons.check_rounded) : null,
                          onTap: () => Navigator.of(context).pop(t),
                        ),
                    ],
                  ),
                );
                if (picked != null) SimklStartTab.instance.pick(picked);
              },
            ),
          ),
          ListTile(
            key: const ValueKey('simkl-home-settings'),
            leading: const Icon(Icons.home_outlined),
            title: Text(s.Hw_Set_Title),
            subtitle: Text(s.Skh_Settings_Desc),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const SimklHomeSettingsPage()),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.translate_rounded),
            title: Text(s.Skm_Settings_Title_Language),
            subtitle: Text(switch (SimklTitlePreference.language) {
              SimklTitleLanguage.english => s.Skm_Title_English,
              SimklTitleLanguage.romaji => s.Skm_Title_Romaji,
              SimklTitleLanguage.original => s.Skm_Title_Original,
            }),
            trailing: const Icon(Icons.open_in_new_rounded),
            // Simkl keeps it in the account: it is changed on simkl.com and read from there.
            onTap: () => launchWebView(simklSettingsUrl, context: context),
          ),
          ListTile(
            leading: const Icon(Icons.manage_accounts_outlined),
            title: Text(s.Skm_Settings_On_Simkl),
            subtitle: Text(s.Skm_Settings_On_Simkl_Desc),
            trailing: const Icon(Icons.open_in_new_rounded),
            onTap: () => launchWebView(simklSettingsUrl, context: context),
          ),
          const SimklQuickAddTile(),
          TrackerAddStatusTile(tracker: AccountType.simkl, anime: true, title: s.Tas_Add_Titles),
          const TrackerYoutubeSwitch(tracker: AccountType.simkl),
          header(s.Skm_Settings_App),
          for (final section in appSections)
            ListTile(
              leading: Icon(section.icon),
              title: Text(section.title),
              subtitle: Text(section.description, maxLines: 2, overflow: TextOverflow.ellipsis),
              onTap: () => AppRoutes.openSettingsPage(context, section),
            ),
          SizedBox(height: 24 + MediaQuery.paddingOf(context).bottom),
        ],
      ),
    );
  }
}

/// What the "+" of a title off the list does on Simkl: add it at once or open the edit sheet
/// (MyAnimeList's "Add to list action" row and picker, with Simkl's own saved choice).
class SimklQuickAddTile extends StatelessWidget {
  const SimklQuickAddTile({super.key});

  static List<SelectOption<SimklQuickAddAction>> options() => [
        SelectOption(SimklQuickAddAction.addToList, S.current.Prefs_Quick_Add_Direct,
            icon: Icons.playlist_add_rounded),
        SelectOption(SimklQuickAddAction.openSheet, S.current.Prefs_Quick_Add_Sheet, icon: Icons.edit_outlined),
      ];

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final theme = Theme.of(context);
    return ValueListenableBuilder<SimklQuickAddAction>(
      valueListenable: SimklQuickAdd.notifier,
      builder: (context, current, _) {
        final all = options();
        return ListTile(
          key: const ValueKey('simkl-quick-add-action'),
          leading: const Icon(Icons.add_circle_outline_rounded),
          title: Text(s.Prefs_Quick_Add_Action),
          subtitle: Text(s.Prefs_Quick_Add_Action_Desc),
          trailing: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 132),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    labelOf(all, current) ?? '',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: theme.textTheme.labelLarge?.copyWith(color: theme.colorScheme.primary),
                  ),
                ),
                Icon(Icons.arrow_drop_down, color: theme.colorScheme.primary),
              ],
            ),
          ),
          onTap: () async {
            final picked = await showSelectSheet<SimklQuickAddAction>(
              context,
              options: all,
              selected: current,
              title: s.Prefs_Quick_Add_Action,
            );
            if (picked != null) SimklQuickAdd.set(picked);
          },
        );
      },
    );
  }
}
