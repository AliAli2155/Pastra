import 'package:flutter_test/flutter_test.dart';
import 'package:pastra/engine/pastra_ai.dart';
import 'package:pastra/online/lobby.dart';

void main() {
  const now = 10000000000;

  Map<String, Object?> entry({
    String host = 'h1',
    int players = 2,
    int joined = 1,
    int created = now - 1000,
    String level = 'hard',
    String name = 'Ali',
  }) =>
      <String, Object?>{
        'host': host,
        'name': name,
        'players': players,
        'joined': joined,
        'created': created,
        'level': level,
      };

  test('open tables: newest first, with their data', () {
    final tables = OpenTable.parseAll(
      <String, Object?>{
        '1111': entry(created: now - 5000),
        '2222': entry(host: 'h2', players: 4, joined: 2, created: now - 100, level: 'easy', name: 'Maria'),
      },
      now: now,
    );
    expect(tables.map((t) => t.code).toList(), <String>['2222', '1111']);
    expect(tables.first.players, 4);
    expect(tables.first.joined, 2);
    expect(tables.first.free, 2);
    expect(tables.first.level, AiLevel.easy);
    expect(tables.first.name, 'Maria');
    expect(tables.last.level, AiLevel.hard);
  });

  test('full, stale, own and broken tables are not listed', () {
    final tables = OpenTable.parseAll(
      <String, Object?>{
        'full': entry(joined: 2),
        'old': entry(created: now - OpenTable.maxAge.inMilliseconds - 1),
        'mine': entry(host: 'me'),
        'bad players': entry(players: 3),
        'empty': entry(joined: 0),
        'junk': 'nope',
        'ok': entry(),
      },
      now: now,
      exceptHost: 'me',
    );
    expect(tables.map((t) => t.code).toList(), <String>['ok']);
  });

  test('one broken entry does not hide the other tables', () {
    for (final wrong in <Map<String, Object?>>[
      <String, Object?>{'players': 'x'},
      <String, Object?>{'joined': 'x'},
      <String, Object?>{'created': 'x'},
      <String, Object?>{'host': 5},
      <String, Object?>{'level': 5},
      <String, Object?>{'stake': 'x'},
      <String, Object?>{'name': 5},
    ]) {
      final tables = OpenTable.parseAll(
        <String, Object?>{'1111': entry(), '2222': <String, Object?>{...entry(host: 'evil'), ...wrong}},
        now: now,
      );
      expect(tables.map((t) => t.code), contains('1111'), reason: '$wrong');
    }
  });

  test('a table from the future is not listed, a long name is cut', () {
    final tables = OpenTable.parseAll(
      <String, Object?>{
        'future': entry(created: now + const Duration(days: 2).inMilliseconds),
        'fast clock': entry(created: now + 60000, name: 'x' * 100000),
      },
      now: now,
    );
    expect(tables.map((t) => t.code).toList(), <String>['fast clock']);
    expect(tables.single.name, 'x' * 16);
  });

  test('no lobby at all', () {
    expect(OpenTable.parseAll(null, now: now), isEmpty);
    expect(OpenTable.parseAll('x', now: now), isEmpty);
  });

  test('quick match prefers 1v1, then the table that starts soonest', () {
    final tables = OpenTable.parseAll(
      <String, Object?>{
        'a': entry(players: 4, joined: 3, created: now - 10),
        'b': entry(created: now - 500),
        'c': entry(players: 4, joined: 1, created: now - 5),
        'd': entry(created: now - 100),
      },
      now: now,
    );
    expect(Lobby.forQuickMatch(tables).map((t) => t.code).toList(), <String>['d', 'b', 'a', 'c']);
  });
}
