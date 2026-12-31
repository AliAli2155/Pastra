import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastra/engine/cards.dart';
import 'package:pastra/engine/game_state.dart';
import 'package:pastra/engine/pastra_ai.dart';
import 'package:pastra/engine/pastra_engine.dart';
import 'package:pastra/engine/rules.dart';
import 'package:pastra/game/app_settings.dart';
import 'package:pastra/game/game_controller.dart';
import 'package:pastra/game/online_link.dart';
import 'package:pastra/game/seats.dart';
import 'package:pastra/l10n/strings.dart';
import 'package:pastra/l10n/translations.dart';
import 'package:pastra/online/room_social.dart';
import 'package:pastra/ui/fx/fx.dart';
import 'package:pastra/ui/screens/game_screen.dart';
import 'package:pastra/ui/widgets/playing_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/jack_table.dart';

/// The host's side of a room, without a network.
class _FakeLink implements OnlineLink {
  @override
  bool isRemoteOnline(int seat) => true;

  @override
  void reportStandIns(Set<int> seats) {}

  @override
  void sendMove(int card) {}

  @override
  void sendReady(int round) {}

  @override
  int get stake => 0;

  @override
  RoomSocial get social => throw UnimplementedError();

  @override
  String get code => '1234';

  @override
  int get players => 2;

  @override
  void close() {}
}

void main() {
  Fx.forceLow();

  group('the rule: a jack goes to an empty table only with another one in the hand', () {
    for (final rules in const <PastraRules>[PastraRules.pileDefaults, PastraRules.sumsDefaults]) {
      test(rules.variant.name, () {
        final one = jackTable(hand: <int>[seven, jack, queen], rules: rules);
        expect(PastraEngine.mayPlay(one, jack), isFalse);
        expect(PastraEngine.playable(one), <int>[seven, queen]);
        expect(() => PastraEngine.applyMove(one, jack), throwsArgumentError);
        expect(one.hands[0], <int>[seven, jack, queen], reason: 'nothing happened');
        PastraEngine.applyMove(one, seven);
        expect(one.table, <int>[seven]);

        // Two of them: either may go.
        final two = jackTable(hand: <int>[seven, jack, jack2], rules: rules);
        expect(PastraEngine.playable(two), <int>[seven, jack, jack2]);
        PastraEngine.applyMove(two, jack2);
        expect(two.table, <int>[jack2]);

        // Something lies there: it takes it, as always.
        final full = jackTable(hand: <int>[seven, jack], table: <int>[queen], rules: rules);
        expect(PastraEngine.playable(full), <int>[seven, jack]);
        expect(PastraEngine.applyMove(full, jack).captured, <int>[queen]);

        // The last card of the hand: there is no other one to play.
        final last = jackTable(hand: <int>[jack], rules: rules);
        expect(PastraEngine.playable(last), <int>[jack]);
        PastraEngine.applyMove(last, jack);
        expect(last.table, <int>[jack]);
      });
    }

    test('it does not say what others hold: only the player to move is looked at', () {
      final s = jackTable(hand: <int>[seven, jack]);
      s.hands[1] = <int>[jack2, queen];
      expect(PastraEngine.mayPlay(s, jack), isFalse);
    });
  });

  test('it is written in the rules, in every language and on the site', () {
    for (final lang in kRules.keys) {
      for (final kind in GameVariant.values) {
        final how = Strings(lang).rulesSections(kind)[2][1].split('\n').where((l) => l.startsWith('•'));
        expect(how, hasLength(4), reason: '$lang ${kind.name}');
      }
    }
    for (final (file, words) in <(String, String)>[
      ('web/rules.html', 'when it is your last card'),
      ('web/rules-el.html', 'όταν είναι το τελευταίο σου φύλλο'),
    ]) {
      expect(words.allMatches(File(file).readAsStringSync()), hasLength(2), reason: file);
    }
  });

  group('the computer keeps to it', () {
    for (final level in AiLevel.values) {
      test(level.name, () async {
        for (final deck in <bool>[true, false]) {
          for (var seed = 0; seed < 25; seed++) {
            // Bad cards beside it, so that the jack would be the cheapest.
            final s = jackTable(hand: <int>[Cards.tenOfDiamonds, jack, Cards.twoOfClubs], deck: deck);
            expect(PastraAI.chooseCard(s.copy(), level, Random(seed)), isNot(jack));
            if (seed < 4) expect(await PastraAI.chooseCardSliced(s.copy(), level, Random(seed)), isNot(jack));
          }
        }
      });
    }

    test('whole games, two and four players, both kinds', () {
      var met = 0;
      for (final rules in const <PastraRules>[PastraRules.pileDefaults, PastraRules.sumsDefaults]) {
        for (final players in <int>[2, 4]) {
          for (var seed = 0; seed < 6; seed++) {
            final rng = Random(seed);
            final s = PastraEngine.newGame(rules: rules.copyWith(targetScore: 51), numPlayers: players, seed: seed);
            const levels = <AiLevel>[AiLevel.beginner, AiLevel.easy, AiLevel.medium];
            while (s.phase != GamePhase.gameOver) {
              if (s.phase == GamePhase.roundOver) {
                PastraEngine.startNextRound(s);
                continue;
              }
              if (PastraEngine.playable(s).length < s.hands[s.current].length) met++;
              PastraEngine.applyMove(s, PastraAI.chooseCard(s.copy(), levels[seed % 3], rng));
              PastraEngine.advanceAuto(s);
            }
          }
        }
      }
      expect(met, greaterThan(20), reason: 'it does come up');
    });
  });

  group('at the table', () {
    Future<GameController> open(
      WidgetTester tester,
      GameState state, {
      bool online = false,
      int seconds = 0,
      bool screen = false,
    }) async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'language': 'en',
        'sound': false,
        'tutorialDone': true,
        'turnSeconds': seconds,
      });
      final settings = await AppSettings.load();
      final c = GameController(
        settings: settings,
        seats: <SeatInfo>[
          const SeatInfo.human(),
          if (online) const SeatInfo.remote('Eleni') else SeatInfo.lineup(2, AiLevel.easy)[1],
        ],
        state: state,
        link: online ? _FakeLink() : null,
      );
      if (screen) {
        tester.view.physicalSize = const Size(960, 540);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(SettingsScope(settings: settings, child: MaterialApp(home: GameScreen(controller: c))));
      } else {
        c.start();
      }
      await tester.pump(const Duration(milliseconds: 600));
      return c;
    }

    testWidgets('tapped twice or dragged: it stays in the hand', (tester) async {
      final c = await open(tester, jackTable(hand: <int>[seven, jack, queen]));
      expect(c.isHumanTurn, isTrue);
      c
        ..tapHandCard(jack)
        ..tapHandCard(jack)
        ..playCard(jack)
        ..playSelected();
      await tester.pump(const Duration(seconds: 1));
      expect(c.state.hands[0], contains(jack));
      expect(c.state.table, isEmpty);
      expect(c.isHumanTurn, isTrue, reason: 'still my turn');
      c.playCard(seven);
      await tester.pump(const Duration(milliseconds: 100));
      expect(c.state.hands[0], isNot(contains(seven)));
      c.dispose();
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('trying it shows the rule for a moment, choosing it does not', (tester) async {
      final c = await open(tester, jackTable(hand: <int>[seven, jack, queen]), screen: true);
      const s = Strings('en');
      final note = find.byKey(const ValueKey<String>('rule-note'));
      c.tapHandCard(jack);
      await tester.pump(const Duration(milliseconds: 400));
      expect(c.refused, isNull);
      expect(note, findsNothing);
      // Tapped again, or dragged onto the table.
      for (final attempt in <void Function()>[() => c.tapHandCard(jack), () => c.playCard(jack)]) {
        attempt();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(note, findsOneWidget);
        expect(find.descendant(of: note, matching: find.text(s.singleJack)), findsOneWidget);
        expect(find.text(s.singleJack), findsOneWidget, reason: 'said once, not twice');
        await tester.pump(GameController.refusedTime);
        await tester.pump();
        expect(note, findsNothing, reason: 'gone by itself');
      }
      // Another card is chosen: no need to read on.
      c.playCard(jack);
      await tester.pump(const Duration(milliseconds: 400));
      expect(note, findsOneWidget);
      c.tapHandCard(seven);
      await tester.pump();
      expect(note, findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 6));
    });

    testWidgets('the time runs out with the jack selected: another card goes', (tester) async {
      final c = await open(tester, jackTable(hand: <int>[seven, jack, queen]), seconds: 10);
      c.tapHandCard(jack);
      await tester.pump(const Duration(seconds: 10));
      await tester.pump(const Duration(milliseconds: 100));
      expect(c.state.hands[0], contains(jack));
      expect(c.state.hands[0], hasLength(2));
      c.dispose();
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('online: the host refuses it (an old or changed app) and takes the next card', (tester) async {
      final c = await open(tester, jackTable(hand: <int>[seven, jack, queen], current: 1), online: true);
      c.submitRemoteMove(1, jack);
      await tester.pump(const Duration(seconds: 1));
      expect(c.state.hands[1], <int>[seven, jack, queen]);
      expect(c.state.current, 1);
      c.submitRemoteMove(1, queen);
      await tester.pump(const Duration(seconds: 1));
      expect(c.state.hands[1], <int>[seven, jack]);
      c.dispose();
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('the screen says why, and shows it before', (tester) async {
      final c = await open(tester, jackTable(hand: <int>[seven, jack, queen]), screen: true);
      PlayingCardView view(int card) =>
          tester.widget<PlayingCardView>(find.byWidgetPredicate((w) => w is PlayingCardView && w.card == card));
      expect(view(jack).dimmed, isTrue);
      expect(view(seven).dimmed, isFalse);
      const s = Strings('en');
      expect(find.text(s.singleJack), findsNothing);
      c.tapHandCard(jack);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text(s.singleJack), findsOneWidget);
      expect(find.textContaining(s.tapAgain), findsNothing);
      // The other player has something on the table: it is free again.
      c.playCard(seven);
      for (var i = 0; i < 60 && !(c.isHumanTurn && c.state.table.isNotEmpty); i++) {
        await tester.pump(const Duration(milliseconds: 200));
        if (c.isHumanTurn && c.state.table.isEmpty) break;
      }
      if (c.isHumanTurn && c.state.table.isNotEmpty) expect(view(jack).dimmed, isFalse);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 6));
    });
  });
}
