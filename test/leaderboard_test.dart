import 'package:flutter_test/flutter_test.dart';
import 'package:pastra/game/app_settings.dart';
import 'package:pastra/online/leaderboard.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  limitTests();
  test('ranking: most XP first, then wins, then name', () {
    final rows = LeaderEntry.parseAll(<String, Object?>{
      'a': <String, Object?>{'name': 'Bea', 'xp': 500, 'wins': 4, 'games': 9},
      'b': <String, Object?>{'name': 'Ali', 'xp': 900, 'wins': 1, 'games': 2},
      'c': <String, Object?>{'name': 'Zed', 'xp': 500, 'wins': 6, 'games': 9},
      'd': <String, Object?>{'name': 'Cem', 'xp': 500, 'wins': 4, 'games': 5},
    });
    expect(rows.map((r) => r.uid).toList(), <String>['b', 'c', 'a', 'd']);
    expect(rows.first.level, greaterThan(1));
  });

  test('no row before the first game or when hidden', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    expect(Leaderboard.wantsRow(await AppSettings.load()), isFalse);
    SharedPreferences.setMockInitialValues(<String, Object>{'gamesPlayed': 1});
    expect(Leaderboard.wantsRow(await AppSettings.load()), isTrue);
    SharedPreferences.setMockInitialValues(<String, Object>{'gamesPlayed': 1, 'showOnLeaderboard': false});
    expect(Leaderboard.wantsRow(await AppSettings.load()), isFalse);
  });

  test('broken rows are skipped', () {
    final rows = LeaderEntry.parseAll(<String, Object?>{
      'ok': <String, Object?>{'name': ' Ali ', 'xp': 10},
      'noXp': <String, Object?>{'name': 'x'},
      'negative': <String, Object?>{'name': 'x', 'xp': -5},
      'junk': 'nope',
    });
    expect(rows.map((r) => r.uid).toList(), <String>['ok']);
    expect(rows.single.name, 'Ali');
    expect(rows.single.wins, 0);
    expect(LeaderEntry.parseAll(null), isEmpty);
  });

  test('rows written after the end of a season do not count in it', () {
    final rows = LeaderEntry.parseAll(<String, Object?>{
      'ali': <String, Object?>{'name': 'Ali', 'xp': 10, 'updated': 1000},
      'evil': <String, Object?>{'name': 'Evil', 'xp': 5000, 'updated': 2000},
    }, until: 1500);
    expect(rows.map((r) => r.uid).toList(), <String>['ali']);
  });

  test('one row with wrong values does not hide the board', () {
    final rows = LeaderEntry.parseAll(<String, Object?>{
      'ok': <String, Object?>{'name': 'Ali', 'xp': 10},
      'evil': <String, Object?>{'name': 5, 'xp': 5, 'wins': 'x', 'games': 'x', 'lvl': 'x', 'tag': 5, 'pic': 5, 'frame': 5},
    });
    expect(rows.map((r) => r.uid).toList(), <String>['ok', 'evil']);
  });
}

void limitTests() {
  group('leaderboard limits', () {
    Map<Object?, Object?> row({int xp = 0, int games = 0, int updated = 0}) =>
        <Object?, Object?>{'xp': xp, 'games': games, 'updated': updated};

    const today = 20000 * 86400000;
    Map<Object?, Object?> on(int d, {int xp = 0, int dx = 0, int games = 10}) =>
        <Object?, Object?>{...row(xp: xp, games: games), 'd': d, 'dx': dx};

    test('a first row starts with a day of play at most', () {
      expect(Leaderboard.clampGames(40, null), 40);
      expect(Leaderboard.clampGames(9000000, null), Leaderboard.firstGames);
      expect(Leaderboard.dayStart(null, today), 0);
      expect(Leaderboard.clampXp(999999, 100, null, 0), Leaderboard.maxXpDay);
      expect(Leaderboard.clampXp(999999, 2, null, 0), 2 * Leaderboard.xpPerGame + Leaderboard.xpBase);
      expect(Leaderboard.clampXp(500, 10, null, 0), 500);
    });

    test('games and XP can only climb a step per update', () {
      final old = row(xp: 2000, games: 10);
      expect(Leaderboard.clampGames(500, old), 10 + Leaderboard.maxGameStep);
      expect(Leaderboard.clampGames(11, old), 11);
      expect(Leaderboard.clampXp(50000, 13, old, 2000), 2000 + Leaderboard.maxXpStep);
      expect(Leaderboard.clampXp(2100, 13, old, 2000), 2100);
    });

    test('and only so much in a day', () {
      final old = on(today, xp: 24900, dx: 20000, games: 200);
      expect(Leaderboard.dayStart(old, today), 20000);
      expect(Leaderboard.clampXp(30000, 201, old, 20000), 20000 + Leaderboard.maxXpDay);
      // The next day counts from where the row stands, also a row from
      // before there was a daily limit.
      expect(Leaderboard.dayStart(old, today + 86400000), 24900);
      expect(Leaderboard.dayStart(row(xp: 700), today), 700);
      expect(Leaderboard.dayOf(today + 5000), today);
    });

    test('XP is never negative', () {
      expect(Leaderboard.clampXp(-50, 0, null, 0), 0);
    });

    test('updates closer than the minimum gap are refused', () {
      final old = row(updated: 100000);
      expect(Leaderboard.isTooSoon(null, 100000), isFalse);
      expect(Leaderboard.isTooSoon(old, 100000 + 5000), isTrue);
      expect(Leaderboard.isTooSoon(old, 100000 + Leaderboard.minGap.inMilliseconds + 600), isFalse);
    });
  });
}
