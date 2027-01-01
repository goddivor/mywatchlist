import 'package:flutter_test/flutter_test.dart';
import 'package:mywatchlist/services/api/SimKl/simkl_kind.dart';
import 'package:mywatchlist/services/api/SimKl/simkl_models.dart';
import 'package:mywatchlist/widgets/Simkl/calendar/simkl_calendar.dart';
import 'package:mywatchlist/widgets/Simkl/home/simkl_home_week.dart';
import 'package:mywatchlist/widgets/user/list/list_entry_view.dart';

ListEntryView _entry(int id, ListEntryStatus status) => ListEntryView(
      id: id,
      category: 'anime',
      title: 'T$id',
      status: status,
    );

SimklAiring _airing(int id, DateTime at, ListEntryStatus? status, {int episode = 1}) => SimklAiring(
      SimklMedia(simklId: id, kind: SimklKind.anime, title: 'T$id', airDate: at, episode: episode),
      status == null ? null : _entry(id, status),
    );

void main() {
  // Wednesday 2027-01-06, noon.
  final now = DateTime(2027, 1, 6, 12);

  test('the week runs Monday to Sunday, only Watching and Plan to watch titles', () {
    final week = simklGroupWeek([
      _airing(1, DateTime(2027, 1, 4, 20), ListEntryStatus.current), // Monday, already past
      _airing(2, DateTime(2027, 1, 8, 9), ListEntryStatus.planned), // Friday
      _airing(3, DateTime(2027, 1, 8, 8), ListEntryStatus.completed), // not watched any more
      _airing(4, DateTime(2027, 1, 8, 10), null), // not on the list
      _airing(5, DateTime(2027, 1, 11, 9), ListEntryStatus.current), // next Monday
      _airing(6, DateTime(2027, 1, 3, 9), ListEntryStatus.current), // last Sunday
    ], now: now);
    expect(week.keys.toSet(), {DateTime.monday, DateTime.friday});
    expect(week[DateTime.monday]!.single.media.simklId, 1);
    expect(week[DateTime.friday]!.single.media.simklId, 2);
  });

  test('Watching first, then by air time, one slot per title and day', () {
    final week = simklGroupWeek([
      _airing(1, DateTime(2027, 1, 7, 8), ListEntryStatus.planned),
      _airing(2, DateTime(2027, 1, 7, 22), ListEntryStatus.current),
      _airing(2, DateTime(2027, 1, 7, 22, 30), ListEntryStatus.current, episode: 2),
      _airing(3, DateTime(2027, 1, 7, 9), ListEntryStatus.current),
    ], now: now);
    expect(week[DateTime.thursday]!.map((a) => a.media.simklId), [3, 2, 1]);
  });
}
