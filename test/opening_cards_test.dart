import 'package:flutter_test/flutter_test.dart';
import 'package:pastra/engine/pastra_ai.dart';
import 'package:pastra/engine/pastra_engine.dart';
import 'package:pastra/engine/rules.dart';
import 'package:pastra/game/app_settings.dart';
import 'package:pastra/game/game_controller.dart';
import 'package:pastra/game/seats.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The four cards a round opens with: everybody has time to see them before
/// somebody else plays and they are gone.
void main() {
  Future<GameController> deal({
    required int first,
    int players = 2,
    bool fast = false,
    AiLevel level = AiLevel.easy,
    PastraRules rules = PastraRules.pileDefaults,
    int seed = 5,
  }) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'language': 'en',
      'sound': false,
      'haptics': false,
      'turnSeconds': 0,
      'fastAnimations': fast,
    });
    final c = GameController(
      settings: await AppSettings.load(),
      seats: SeatInfo.lineup(players, level),
      state: PastraEngine.newGame(rules: rules, numPlayers: players, seed: seed, firstDealer: (first - 1 + players) % players),
    );
    expect(c.state.current, first);
    c.start();
    return c;
  }

  /// How long (ms) the four cards lay open: from the last one dealt until the
  /// first card is on its way to them.
  Future<int> seenFor(WidgetTester tester, GameController c) async {
    bool open() => PastraEngine.isOpeningPosition(c.state) && c.pending == null;
    bool all() => c.tableShown == null || c.tableShown == 4;
    while (!all()) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    var ms = 0;
    while (open() && ms < 10000) {
      await tester.pump(const Duration(milliseconds: 10));
      ms += 10;
    }
    return ms;
  }

  Future<void> end(WidgetTester tester, GameController c) async {
    c.dispose();
    await tester.pump(const Duration(seconds: 6));
  }

  for (final (players, level) in <(int, AiLevel)>[(2, AiLevel.easy), (2, AiLevel.medium), (4, AiLevel.easy)]) {
    testWidgets('$players players: the computer (${level.name}) starts only when the cards have been seen', (tester) async {
      for (var seed = 1; seed <= 6; seed++) {
        final c = await deal(first: 1, players: players, level: level, seed: seed);
        expect(await seenFor(tester, c), inInclusiveRange(2200, 2800), reason: 'seed $seed');
        await end(tester, c);
      }
    });
  }

  testWidgets('fast animations: shorter, but still time to see them', (tester) async {
    final c = await deal(first: 1, fast: true);
    expect(await seenFor(tester, c), inInclusiveRange(1200, 1700));
    await end(tester, c);
  });

  testWidgets('the sums game: the same time for the cards on the table', (tester) async {
    final c = await deal(first: 1, rules: PastraRules.sumsDefaults);
    expect(await seenFor(tester, c), inInclusiveRange(2200, 3600));
    await end(tester, c);
  });

  testWidgets('who starts themselves does not wait', (tester) async {
    final c = await deal(first: 0);
    while (!c.isHumanTurn) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    c.playCard(c.state.hands[0].first);
    await tester.pump(const Duration(milliseconds: 420));
    expect(PastraEngine.isOpeningPosition(c.state), isFalse);
    await end(tester, c);
  });

  testWidgets('only the first card waits, the next ones come as before', (tester) async {
    final c = await deal(first: 1);
    await seenFor(tester, c);
    while (!c.isHumanTurn) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    c.playCard(c.state.hands[0].first);
    var ms = 0;
    while (!c.isHumanTurn && ms < 6000) {
      await tester.pump(const Duration(milliseconds: 10));
      ms += 10;
    }
    expect(ms, lessThan(3200), reason: 'my card, then the answer of the computer');
    await end(tester, c);
  });
}
