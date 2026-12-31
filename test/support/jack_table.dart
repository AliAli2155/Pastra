import 'package:pastra/engine/cards.dart';
import 'package:pastra/engine/game_state.dart';
import 'package:pastra/engine/pastra_engine.dart';
import 'package:pastra/engine/rules.dart';

final int jack = Cards.make(Cards.clubs, Cards.jack);
final int jack2 = Cards.make(Cards.hearts, Cards.jack);
final int seven = Cards.make(Cards.spades, 7);
final int queen = Cards.make(Cards.clubs, Cards.queen);

/// Seat [current] is to play, in the middle of a round (or in its last deal,
/// without a [deck]). Both hold as many cards; all 52 are somewhere.
GameState jackTable({
  required List<int> hand,
  List<int> table = const <int>[],
  PastraRules rules = PastraRules.pileDefaults,
  int current = 0,
  bool deck = true,
}) {
  final s = PastraEngine.newGame(rules: rules, numPlayers: 2, seed: 7);
  // The jacks last: they end up in a pile.
  final others = <int>[
    for (final jacks in <bool>[false, true])
      for (var c = 0; c < Cards.deckSize; c++)
        if (Cards.isJack(c) == jacks && !hand.contains(c) && !table.contains(c)) c,
  ];
  final n = hand.length;
  final inDeck = deck ? 12 : 0;
  s
    ..current = current
    ..table = List<int>.of(table)
    ..exposed.clear()
    ..deck = others.sublist(n, n + inDeck);
  s.hands[current] = List<int>.of(hand);
  s.hands[1 - current] = others.sublist(0, n);
  s.piles[0]
    ..clear()
    ..addAll(others.sublist(n + inDeck));
  return s;
}
