import 'package:flutter_test/flutter_test.dart';
import 'package:pastra/online/cup_logic.dart';
import 'package:pastra/online/cup_service.dart';

void main() {
  const start = 1800000 * 1000; // a time on the 15- and 30-minute grid
  const signups = <CupSignup>[
    CupSignup('bob', 'Bob', start - 5000),
    CupSignup('ali', 'Ali', start - 9000),
    CupSignup('late', 'Late', start + 10), // after the start: does not count
  ];
  const timeout = Duration(minutes: 20);

  List<CupEntrant> entrants({int teamSize = 1}) =>
      CupBracket.entrantsFor(start, signups, teamSize: teamSize, botNames: 40);

  const long = start + 100 * 60000;

  CupBracket bracket(
    List<CupEntrant> e, {
    int group = 0,
    int now = start + 1000,
    Map<String, List<CupReport>> reports = const <String, List<CupReport>>{},
    Map<String, Map<String, List<int>>> gone = const <String, Map<String, List<int>>>{},
  }) =>
      CupBracket.compute(start: start, group: group, entrants: e, reports: reports, gone: gone, now: now, timeout: timeout);

  String sig(CupEntrant e) => e.members.map((m) => m.uid ?? 'bot${m.botIndex}').join('+');

  test('schedules: quick every 15 min, classic every 30, team at :15 and :45', () {
    expect(CupType.quick.nextStart(start), start + 15 * 60000);
    expect(CupType.quick.nextStart(start - 1), start);
    expect(CupType.quick.currentStart(start + 5), start);
    expect(CupType.classic.nextStart(start), start + 30 * 60000);
    expect(CupType.team.nextStart(start), start + 15 * 60000);
    expect(CupType.team.nextStart(start + 15 * 60000), start + 45 * 60000);
    expect(CupType.team.currentStart(start + 20 * 60000), start + 15 * 60000);
    expect(CupType.quick.rounds, 3);
    expect(CupType.team.rounds, 2);
    expect(CupType.friends.isScheduled, isFalse);
    expect(CupType.friends.maxGroups, 1);
  });

  test('scheduled cups: the choice of mode and points makes a separate cup', () {
    final q = CupType.quick.withOptions(teamSize: 2, targetScore: 101);
    expect(q.teamSize, 2);
    expect(q.targetScore, 101);
    expect(q.nextStart(start), CupType.quick.nextStart(start), reason: 'same schedule');
    expect(q.keyFor(start), 'q2x101_$start');
    expect(CupType.quick.keyFor(start), 'q1x51_$start');
    expect(q.keyFor(start), isNot(CupType.quick.withOptions(teamSize: 1, targetScore: 101).keyFor(start)));
    // The team cup stays 2v2; only its points change.
    final t = CupType.team.withOptions(teamSize: 1, targetScore: 151);
    expect(t.teamSize, 2);
    expect(t.targetScore, 151);
    expect(t.fixedTeams, isTrue);
  });

  test('a friends cup can be 2v2 and to any target', () {
    final f = CupType.friendsWith(teamSize: 2, targetScore: 151);
    expect(f.teamSize, 2);
    expect(f.targetScore, 151);
    expect(f.rounds, 2);
    expect(f.maxGroups, 1);
    expect(f.isScheduled, isFalse);
    expect(f.timeout, greaterThan(CupType.friendsWith(teamSize: 1, targetScore: 51).timeout));
    expect(CupType.friendsWith(teamSize: 1, targetScore: 51).rounds, 3);
  });

  test('the same 8 entrants on every device: players before the start, bots for the rest', () {
    final a = entrants();
    final b = entrants();
    expect(a.length, 8);
    expect(a.map(sig).toList(), b.map(sig).toList());
    final people = a.expand((e) => e.members).where((m) => !m.isBot).map((m) => m.uid).toSet();
    expect(people, <String>{'ali', 'bob'});
    final bots = a.expand((e) => e.members).where((m) => m.isBot).map((m) => m.botIndex).toList();
    expect(bots.length, 6);
    expect(bots.toSet().length, 6, reason: 'different bot names');
  });

  test('team cups pair the 8 players into 4 teams of two', () {
    final teams = entrants(teamSize: 2);
    expect(teams.length, 4);
    expect(teams.every((e) => e.members.length == 2), isTrue);
    final br = bracket(teams);
    expect(br.matches.map((r) => r.length).toList(), <int>[2, 1]);
  });

  test('bot against bot is decided at once, matches with players wait for them', () {
    final e = entrants();
    final br = bracket(e);
    for (final m in br.matches[0]) {
      final bothBots = e[m.a!].isBot && e[m.b!].isBot;
      expect(m.status, bothBots ? CupMatchStatus.done : CupMatchStatus.ready);
      expect(m.readyAt, start);
    }
    expect(br.finished, isFalse);
    expect(br.openMatchOf(br.positionOf('ali'))?.status, CupMatchStatus.ready);
  });

  /// The first match of [ali] against [bob] (seated so that they meet).
  const people = <CupEntrant>[
    CupEntrant(<CupMember>[CupMember.player('ali', 'Ali')]),
    CupEntrant(<CupMember>[CupMember.player('bob', 'Bob')]),
    CupEntrant(<CupMember>[CupMember.player('eva', 'Eva')]),
    CupEntrant(<CupMember>[CupMember.bot(1)]),
    CupEntrant(<CupMember>[CupMember.bot(2)]),
    CupEntrant(<CupMember>[CupMember.bot(3)]),
    CupEntrant(<CupMember>[CupMember.bot(4)]),
    CupEntrant(<CupMember>[CupMember.bot(5)]),
  ];
  const ali = 0;
  const bob = 1;
  CupReport says(String uid, int winner, int after) => CupReport(uid, winner, start + after);
  CupMatch first(List<CupReport> reports, {int now = 1000, Map<String, List<int>> gone = const <String, List<int>>{}}) =>
      bracket(people, now: start + now, reports: <String, List<CupReport>>{'g0r0m0': reports}, gone: <String, Map<String, List<int>>>{'g0r0m0': gone})
          .matches[0][0];

  test('reports move the players on until there is a champion', () {
    final e = entrants();
    final reports = <String, List<CupReport>>{};
    var t = start + 1000;
    for (var guard = 0; guard < 10; guard++) {
      final br = bracket(e, reports: reports, now: t);
      if (br.finished) break;
      for (final round in br.matches) {
        for (final m in round) {
          if (m.status != CupMatchStatus.ready) continue;
          final me = br.positionOf('ali');
          final reporter = m.involves(me) ? 'ali' : 'bob';
          // Ali wins every match (Bob admits it), Bob loses to bots.
          final winner = m.involves(me) ? me : (e[m.a!].has('bob') ? m.b! : m.a!);
          reports[m.id] = <CupReport>[
            CupReport(m.involves(me) && m.involves(br.positionOf('bob')) ? 'bob' : reporter, winner, t += 1000),
          ];
        }
      }
    }
    final br = bracket(e, reports: reports, now: t);
    final me = br.positionOf('ali');
    expect(br.finished, isTrue);
    expect(br.champion, me);
    expect(br.winsOf(me), 3);
    expect(br.lostIn(me), -1);
    expect(br.matches.map((r) => r.length).toList(), <int>[4, 2, 1]);
  });

  test('only the two sides of a match can report it', () {
    expect(first(<CupReport>[says('eva', ali, 500)]).status, CupMatchStatus.ready);
    expect(first(<CupReport>[says('nobody', bob, 500)]).status, CupMatchStatus.ready);
    expect(first(<CupReport>[says('ali', 5, 500)]).status, CupMatchStatus.ready, reason: 'a winner who is not in the match');
    // Eva crowns herself before the final is even known.
    final br = bracket(people, reports: <String, List<CupReport>>{'g0r2m0': <CupReport>[says('eva', 2, 500)]});
    expect(br.finished, isFalse);
  });

  test("the host's word and a player who admits the defeat count at once", () {
    expect(first(<CupReport>[says('ali', ali, 500)]).winner, ali, reason: 'Ali hosts the match');
    expect(first(<CupReport>[says('ali', bob, 500)]).winner, bob);
    expect(first(<CupReport>[says('bob', ali, 500)]).winner, ali);
  });

  test("a guest's victory waits for the host's word", () {
    final claim = says('bob', bob, 100000);
    final wait = CupRules.confirm.inMilliseconds;
    expect(first(<CupReport>[claim], now: 100500).status, CupMatchStatus.ready);
    expect(first(<CupReport>[claim, says('ali', bob, 100800)], now: 101000).winner, bob);
    expect(first(<CupReport>[claim, says('ali', ali, 100800)], now: 101000).winner, ali, reason: 'the game was not over');
    // The host is gone and never says anything.
    final alone = first(<CupReport>[claim], now: 100000 + wait);
    expect(alone.winner, bob);
    expect(alone.doneAt, start + 100000 + wait);
    // Too late to change it.
    expect(first(<CupReport>[claim, says('ali', ali, 100001 + wait)], now: 200000 + wait).winner, bob);
  });

  test("the host's partner cannot decide the match", () {
    const teams = <CupEntrant>[
      CupEntrant(<CupMember>[CupMember.player('ali', ''), CupMember.player('eva', '')]),
      CupEntrant(<CupMember>[CupMember.player('bob', ''), CupMember.player('dora', '')]),
      CupEntrant(<CupMember>[CupMember.bot(2), CupMember.bot(3)]),
      CupEntrant(<CupMember>[CupMember.bot(4), CupMember.bot(5)]),
    ];
    CupMatch team(CupReport r) =>
        bracket(teams, now: start + 300000, reports: <String, List<CupReport>>{'g0r0m0': <CupReport>[r]}).matches[0][0];
    expect(team(says('eva', 0, 500)).status, CupMatchStatus.ready);
    expect(team(says('eva', 1, 500)).winner, 1);
    expect(team(says('dora', 1, 500)).winner, 1);
  });

  test('the host has to answer a guest who says they won', () {
    final br = bracket(people);
    final m = br.matches[0][0];
    expect(br.hosts('ali', m), isTrue);
    expect(br.hosts('bob', m), isFalse);
    expect(br.unanswered(m, const <CupReport>[]), isFalse);
    expect(br.unanswered(m, <CupReport>[says('bob', bob, 500)]), isTrue);
    expect(br.unanswered(m, <CupReport>[says('bob', bob, 500), says('ali', bob, 600)]), isFalse);
    expect(br.unanswered(m, <CupReport>[says('eva', bob, 500)]), isFalse);
  });

  test('a report from before the match was known is not one', () {
    expect(first(<CupReport>[says('ali', ali, -500)]).status, CupMatchStatus.ready);
  });

  test('an absent player loses once the time to come is over', () {
    final noShow = CupRules.noShow.inMilliseconds;
    expect(first(const <CupReport>[], now: noShow, gone: <String, List<int>>{'bob': <int>[start + 1000]}).status, CupMatchStatus.ready);
    final m = first(const <CupReport>[], now: noShow + 900, gone: <String, List<int>>{'bob': <int>[start + 1000, start + noShow + 500]});
    expect(m.winner, ali);
    expect(m.doneAt, start + noShow + 500);
    // Nobody can be called absent who does not play in this match.
    expect(first(const <CupReport>[], now: noShow + 900, gone: <String, List<int>>{'eva': <int>[start + noShow]}).status, CupMatchStatus.ready);
    // In a team both have to be away.
    const teams = <CupEntrant>[
      CupEntrant(<CupMember>[CupMember.player('ali', ''), CupMember.player('eva', '')]),
      CupEntrant(<CupMember>[CupMember.player('bob', ''), CupMember.bot(1)]),
      CupEntrant(<CupMember>[CupMember.bot(2), CupMember.bot(3)]),
      CupEntrant(<CupMember>[CupMember.bot(4), CupMember.bot(5)]),
    ];
    CupMatch team(Map<String, List<int>> gone) =>
        bracket(teams, now: start + noShow + 900, gone: <String, Map<String, List<int>>>{'g0r0m0': gone}).matches[0][0];
    expect(team(<String, List<int>>{'ali': <int>[start + noShow]}).status, CupMatchStatus.ready);
    expect(team(<String, List<int>>{'ali': <int>[start + noShow], 'eva': <int>[start + noShow + 1]}).winner, 1);
    expect(team(<String, List<int>>{'bob': <int>[start + noShow]}).winner, 0);
  });

  test('a match nobody decided is decided at the timeout, the same on every device', () {
    final late = timeout.inMilliseconds;
    expect(first(const <CupReport>[], now: late - 1).status, CupMatchStatus.ready);
    final m = first(const <CupReport>[], now: late);
    expect(m.winner, anyOf(ali, bob));
    expect(m.doneAt, start + late);
    expect(bracket(people, now: long).finished, isTrue);
  });

  test('who is reported absent: only a side with nobody there', () {
    final br = bracket(people);
    final noShow = start + CupRules.noShow.inMilliseconds;
    List<String> at(int t, Set<String> here) => <String>[for (final a in br.absences(t, here)) '${a.matchId} ${a.uid}'];
    expect(at(noShow - 1, <String>{}), isEmpty);
    expect(at(noShow, <String>{'ali', 'bob', 'eva'}), isEmpty);
    expect(at(noShow, <String>{'ali', 'eva'}), <String>['g0r0m0 bob']);
    expect(at(noShow, <String>{}), <String>['g0r0m0 ali', 'g0r0m0 bob', 'g0r0m1 eva']);
  });

  test('the database entries of a cup: registrations for its start only, reports, absences', () {
    final data = CupData.parse('q1x51_$start', <String, Object?>{
      'players': <String, Object?>{
        'ali': <String, Object?>{'name': 'Ali', 't': start - 100, 's': start},
        'evil': <String, Object?>{'name': 'Evil', 't': start - 100, 's': start + 1},
        'evil2': <String, Object?>{'name': 'Evil', 't': start - 100},
      },
      'online': <String, Object?>{'ali': true, 'evil': 5},
      'reports': <String, Object?>{
        'g0r0m0': <String, Object?>{'ali': <String, Object?>{'w': 3, 't': 7}, 'evil': 'x', 'evil2': <String, Object?>{'w': 'x', 't': 7}},
        'g0r0m1': 5,
      },
      'gone': <String, Object?>{
        'g0r0m0': <String, Object?>{'bob': <String, Object?>{'ali': 9, 'evil': 'x'}, 'eva': 5},
      },
    }, scheduledStart: start);
    expect(data.signups.map((s) => s.uid), <String>['ali']);
    expect(data.present, <String>{'ali'});
    expect(data.reports['g0r0m0']!.map((r) => (r.uid, r.winner, r.time)), <Object>[('ali', 3, 7)]);
    expect(data.reports['g0r0m1'] ?? const <CupReport>[], isEmpty);
    expect(data.gone['g0r0m0'], <String, List<int>>{'bob': <int>[9]});
    // A friends cup has no fixed start.
    final friends = CupData.parse('f12345', <String, Object?>{
      'players': <String, Object?>{'ali': <String, Object?>{'name': 'Ali', 't': 5}},
      'meta': <String, Object?>{'host': 'ali'},
    });
    expect(friends.signups, hasLength(1));
  });

  test('seating: the first person hosts on seat 0, partners on 0 and 2', () {
    const bot1 = CupMember.bot(1);
    const bot2 = CupMember.bot(2);
    const bot3 = CupMember.bot(3);
    const ali = CupMember.player('ali', 'Ali');
    const bob = CupMember.player('bob', 'Bob');
    final oneVsOne = CupBracket.seating(const CupEntrant(<CupMember>[bot1]), const CupEntrant(<CupMember>[ali]));
    expect(oneVsOne.map((m) => m.uid).toList(), <String?>['ali', null]);
    final team = CupBracket.seating(
      const CupEntrant(<CupMember>[bot1, bob]),
      const CupEntrant(<CupMember>[ali, bot2]),
    );
    expect(team[0].uid, 'bob');
    expect(team[2].botIndex, 1, reason: "bob's partner sits opposite him");
    expect(<int>{team[1].botIndex, team[3].botIndex}.contains(2), isTrue);
    expect(team.where((m) => m.uid == 'ali').length, 1);
    expect(team.contains(bot3), isFalse);
  });

  test('players 9 and up play a second bracket at the same time', () {
    final many = <CupSignup>[
      for (var i = 0; i < 10; i++) CupSignup('p$i', 'P$i', start - 100000 + i),
    ];
    expect(CupBracket.groupCount(start, many), 2);
    expect(CupBracket.groupOf(start, many, 'p0'), 0);
    expect(CupBracket.groupOf(start, many, 'p8'), 1);
    expect(CupBracket.groupOf(start, many, 'nobody'), -1);
    expect(CupBracket.groupOf(start, many, 'p8', maxGroups: 1), -1, reason: 'a friends cup is one bracket');
    final g1 = CupBracket.entrantsFor(start, many, group: 1, botNames: 40);
    expect(g1.expand((e) => e.members).where((m) => !m.isBot).map((m) => m.uid).toSet(), <String>{'p8', 'p9'});
    final br = bracket(g1, group: 1);
    expect(br.matches.expand((r) => r).every((m) => m.id.startsWith('g1')), isTrue);
  });

  test('there is a last group', () {
    final crowd = <CupSignup>[
      for (var i = 0; i < CupRules.size * CupRules.maxGroups + 3; i++) CupSignup('u$i', '', start - 1000000 + i),
    ];
    expect(CupBracket.groupCount(start, crowd), CupRules.maxGroups);
    expect(CupBracket.groupOf(start, crowd, 'u${CupRules.size * CupRules.maxGroups}'), -1);
  });

  test('the cup random numbers are fixed (same on phone and web)', () {
    final r = CupRandom(12345);
    final first = (12346 * 48271) % 2147483647;
    expect(r.nextInt(1000), first % 1000);
    final list = CupRandom(7).shuffled(List<int>.generate(10, (i) => i));
    expect(list.toSet(), Set<int>.from(List<int>.generate(10, (i) => i)));
  });
}
