import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pastra/engine/game_state.dart';
import 'package:pastra/engine/pastra_ai.dart';
import 'package:pastra/engine/pastra_engine.dart';
import 'package:pastra/engine/rules.dart';
import 'package:pastra/game/app_settings.dart';
import 'package:pastra/game/game_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Nobody can work out the hidden cards: a real game is not shuffled from a
/// number (the clock, a seed) that could be guessed and tried.
void main() {
  String cards(GameState s) => '${s.hands}${s.table}${s.deck}';

  test('two games started in the same moment have different cards', () {
    final games = <String>{
      for (var i = 0; i < 20; i++) cards(PastraEngine.newGame(rules: PastraRules.pileDefaults, numPlayers: 2)),
    };
    expect(games, hasLength(20));
  });

  test('knowing the whole state does not tell the next round', () {
    final s = PastraEngine.newGame(rules: PastraRules.pileDefaults, numPlayers: 2)..phase = GamePhase.roundOver;
    final saved = s.toJson();
    final next = <String>{};
    for (var i = 0; i < 20; i++) {
      final copy = GameState.fromJson(saved);
      PastraEngine.startNextRound(copy);
      next.add(cards(copy));
    }
    expect(next, hasLength(20));
  });

  test('a seed still gives the same cards every time (tests, screenshots)', () {
    GameState game() => PastraEngine.newGame(rules: PastraRules.pileDefaults, numPlayers: 4, seed: 12);
    expect(cards(game()), cards(game()));
  });

  test('a game with secret cards is a whole deck', () {
    for (var i = 0; i < 200; i++) {
      final s = PastraEngine.newGame(rules: i.isEven ? PastraRules.pileDefaults : PastraRules.sumsDefaults, numPlayers: i % 3 == 0 ? 4 : 2);
      final all = <int>[...s.deck, ...s.table, for (final h in s.hands) ...h]..sort();
      expect(all, List<int>.generate(52, (i) => i));
      for (final h in s.hands) {
        expect(PastraEngine.hasFourOfAKind(h), isFalse);
      }
    }
  });

  test('every game of the app is shuffled secretly', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final settings = await AppSettings.load();
    final c = GameController.newGame(settings, players: 2, level: AiLevel.easy);
    expect(c.state.seed, PastraEngine.secret);
    c.dispose();
    // No screen or room gives a seed of its own.
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      final code = f.readAsStringSync();
      for (final call in RegExp(r'PastraEngine\.newGame\(([^;]*);').allMatches(code)) {
        expect(call.group(1), isNot(contains('seed:')), reason: f.path);
      }
    }
  });
}
