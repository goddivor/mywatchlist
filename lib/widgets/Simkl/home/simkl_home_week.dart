import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mywatchlist/generated/l10n.dart';
import 'package:mywatchlist/pages/Simkl/simkl_calendar_screen.dart';
import 'package:mywatchlist/services/api/SimKl/simkl_discover_service.dart' show SimklDiscoverService;
import 'package:mywatchlist/services/api/SimKl/simkl_kind.dart';
import 'package:mywatchlist/services/api/SimKl/simkl_models.dart';
import 'package:mywatchlist/user/Simkl/simkl_home_preferences.dart';
import 'package:mywatchlist/widgets/Simkl/calendar/simkl_calendar.dart';
import 'package:mywatchlist/widgets/Simkl/home/simkl_home_card.dart';
import 'package:mywatchlist/widgets/common/app_image.dart';
import 'package:mywatchlist/widgets/home/home_sections.dart' show HomeAsync;
import 'package:mywatchlist/widgets/loading/shimmercolor.dart';
import 'package:mywatchlist/widgets/user/list/list_entry_view.dart';

/// The calendar episodes of the user's Watching and Plan to watch titles, by weekday
/// (`DateTime.monday`..`DateTime.sunday`) of the calendar week holding [now] (Monday 00:00 to
/// next Monday 00:00, local time): an episode of next week never lands on a day already past.
/// Each day lists Watching titles first, then by air time.
Map<int, List<SimklAiring>> simklGroupWeek(List<SimklAiring> airings, {required DateTime now}) {
  final local = now.toLocal();
  final monday = DateTime(local.year, local.month, local.day - (local.weekday - DateTime.monday));
  final nextMonday = DateTime(monday.year, monday.month, monday.day + 7);
  final byDay = <int, List<SimklAiring>>{};
  final seen = <String>{};
  for (final a in airings) {
    final status = a.entry?.status;
    if (status != ListEntryStatus.current && status != ListEntryStatus.planned) continue;
    final at = a.media.airDate?.toLocal();
    if (at == null || at.isBefore(monday) || !at.isBefore(nextMonday)) continue;
    // One slot per title and day, whatever the number of episodes that day.
    if (!seen.add('${at.weekday}:${a.media.kind.name}:${a.media.simklId}')) continue;
    byDay.putIfAbsent(at.weekday, () => []).add(a);
  }
  for (final day in byDay.values) {
    day.sort((a, b) {
      final wa = a.entry?.status == ListEntryStatus.current ? 0 : 1;
      final wb = b.entry?.status == ListEntryStatus.current ? 0 : 1;
      if (wa != wb) return wa.compareTo(wb);
      return a.media.airDate!.compareTo(b.media.airDate!);
    });
  }
  return byDay;
}

/// "Airing this week" on the Simkl home, drawn like MyAnimeList's: a Monday..Sunday strip, today
/// highlighted, each day the poster of the first of the user's titles airing that day with a
/// `+N` badge, a dashed slot when nothing airs. Read from Simkl's calendar files and the user's
/// Simkl lists; the header and every day open Simkl's calendar.
class SimklHomeWeekSection extends StatelessWidget {
  final SimklHomeSection section;
  final int refresh;

  /// Test hooks.
  final DateTime? now;
  final Future<Map<int, List<SimklAiring>>> Function()? load;

  const SimklHomeWeekSection({super.key, required this.section, required this.refresh, this.now, this.load});

  List<SimklKind> get _kinds => switch (section.kind) {
        SimklHomeKind.tv => const [SimklKind.tv],
        SimklHomeKind.anime => const [SimklKind.anime],
        SimklHomeKind.movie => const [SimklKind.movie],
        SimklHomeKind.all => const [SimklKind.tv, SimklKind.anime],
      };

  Future<Map<int, List<SimklAiring>>> _load() async {
    final list = simklListById();
    final answers = await Future.wait([
      for (final k in _kinds)
        SimklDiscoverService.instance.cdn.calendar(kind: k).then<List<SimklMedia>?>(
              (v) => v,
              onError: (Object _) => null,
            ),
    ]);
    if (answers.every((a) => a == null)) throw StateError('Simkl calendar unreachable');
    final byId = await list;
    return simklGroupWeek([
      for (final a in answers)
        for (final m in a ?? const <SimklMedia>[]) SimklAiring(m, byId[m.simklId]),
    ], now: now ?? DateTime.now());
  }

  void _open(BuildContext context) {
    final single = section.kind.single;
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => single == null ? const SimklCalendarScreen() : SimklCalendarPage(kind: single),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context).toString();
    final today = (now ?? DateTime.now()).toLocal().weekday;
    // 2024-01-01 is a Monday: 1..7 gives Mon..Sun in the app language.
    String weekday(int day) => DateFormat.E(locale).format(DateTime(2024, 1, day)).replaceAll('.', '').toUpperCase();

    Widget strip(Map<int, List<SimklAiring>>? byDay) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 15),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var day = DateTime.monday; day <= DateTime.sunday; day++) ...[
                if (day > DateTime.monday) const SizedBox(width: 6),
                Expanded(
                  child: _DaySlot(
                    label: weekday(day),
                    isToday: day == today,
                    loading: byDay == null,
                    airings: byDay?[day] ?? const [],
                    onTap: () => _open(context),
                  ),
                ),
              ],
            ],
          ),
        );

    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SimklHomeHeader(title: section.displayTitle, onTap: () => _open(context)),
          const SizedBox(height: 6),
          HomeAsync<Map<int, List<SimklAiring>>>(
            cacheKey: 'simkl_home_week_${section.kind.name}',
            maxAge: const Duration(minutes: 30),
            refresh: refresh,
            load: load ?? _load,
            loading: strip(null),
            builder: (context, byDay) => strip(byDay),
          ),
        ],
      ),
    );
  }
}

class _DaySlot extends StatelessWidget {
  final String label;
  final bool isToday;
  final bool loading;
  final List<SimklAiring> airings;
  final VoidCallback onTap;

  const _DaySlot({
    required this.label,
    required this.isToday,
    required this.loading,
    required this.airings,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final todayColor = scheme.primary;
    final radius = BorderRadius.circular(10);
    final first = airings.isEmpty ? null : airings.first;
    final extra = airings.length > 1 ? airings.length - 1 : 0;

    return Semantics(
      button: true,
      label: first == null
          ? '$label, ${S.current.Cal_Empty_Schedule}'
          : '$label, ${first.media.title}${extra > 0 ? ' +$extra' : ''}',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.clip,
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: 11.5,
                fontWeight: isToday ? FontWeight.w700 : FontWeight.w500,
                color: isToday ? todayColor : scheme.onSurfaceVariant,
                letterSpacing: 0.3,
              ),
            ),
            const SizedBox(height: 8),
            AspectRatio(
              aspectRatio: 0.65,
              child: loading
                  ? ShimmerColor(
                      DecoratedBox(
                          decoration: BoxDecoration(color: scheme.surfaceContainerHighest, borderRadius: radius)),
                    )
                  : first == null
                      ? CustomPaint(
                          painter: _DashedRRectPainter(
                            color: isToday
                                ? todayColor.withValues(alpha: 0.75)
                                : scheme.outlineVariant.withValues(alpha: 0.65),
                            radius: 10,
                          ),
                          child: const SizedBox.expand(),
                        )
                      : Stack(
                          fit: StackFit.expand,
                          clipBehavior: Clip.none,
                          children: [
                            Container(
                              decoration: BoxDecoration(
                                borderRadius: radius,
                                border: isToday ? Border.all(color: todayColor, width: 2) : null,
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(isToday ? 8 : 10),
                                child: AppImage(
                                  url: first.media.posterUrl,
                                  fit: BoxFit.cover,
                                  placeholderColor: scheme.surfaceContainerHighest,
                                  semanticLabel: first.media.title,
                                ),
                              ),
                            ),
                            if (extra > 0)
                              PositionedDirectional(
                                bottom: -2,
                                end: -2,
                                child: Container(
                                  constraints: const BoxConstraints(minWidth: 20),
                                  height: 20,
                                  padding: EdgeInsets.symmetric(horizontal: extra < 10 ? 0 : 5),
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: const Color(0xE6141414),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    '+$extra',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      fontSize: 9.5,
                                      height: 1.0,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DashedRRectPainter extends CustomPainter {
  static const double _strokeWidth = 1.25;
  static const double _dashLength = 5;
  static const double _gapLength = 4;

  final Color color;
  final double radius;

  const _DashedRRectPainter({required this.color, required this.radius});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = _strokeWidth;
    final rrect = RRect.fromRectAndRadius((Offset.zero & size).deflate(_strokeWidth / 2), Radius.circular(radius));
    for (final metric in (Path()..addRRect(rrect)).computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = math.min(distance + _dashLength, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance += _dashLength + _gapLength;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRRectPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}
