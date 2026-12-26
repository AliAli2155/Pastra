import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastra/engine/pastra_engine.dart';
import 'package:pastra/engine/rules.dart';
import 'package:pastra/ui/table_layout.dart';

/// The deck lies between the dealer of the round and the player who starts
/// (on the dealer's right, play goes anticlockwise), and never on a hand, a
/// pile or a seat.
void main() {
  // Where the deck must be for each dealer: (right half?, bottom half?).
  const expected = <int, Map<int, (bool, bool)>>{
    2: <int, (bool, bool)>{0: (true, true), 1: (false, false)},
    4: <int, (bool, bool)>{0: (true, true), 1: (true, false), 2: (false, false), 3: (false, true)},
  };

  test('in a 2v2 game the corner touches the dealer and the starter', () {
    for (var dealer = 0; dealer < 4; dealer++) {
      final state = PastraEngine.newGame(rules: const PastraRules(), numPlayers: 4, seed: 3, firstDealer: dealer);
      final (right, bottom) = expected[4]![dealer]!;
      final corner = <SeatSide>{right ? SeatSide.right : SeatSide.left, bottom ? SeatSide.bottom : SeatSide.top};
      expect(<SeatSide>{TableLayout.sideOf(dealer, 4), TableLayout.sideOf(state.current, 4)}, corner);
    }
  });

  // A window as high as it is wide has less room beside my hand: there the
  // deck lies above it, never off the table or on my cards.
  for (final size in <Size>[const Size(992, 1050), const Size(768, 960), const Size(700, 640)]) {
    for (final (players, dealer) in <(int, int)>[(2, 0), (4, 0), (4, 3)]) {
      test('the deck keeps clear of my hand at ${size.width.toInt()}x${size.height.toInt()}, dealer $dealer of $players', () {
        final state =
            PastraEngine.newGame(rules: const PastraRules(), numPlayers: players, seed: 3, firstDealer: dealer);
        final layout = TableLayout.compute(
          size: size,
          state: state,
          selected: null,
          pending: null,
          highlighted: const <int>{},
          scale: TableLayout.scaleFor(size),
        );
        for (final card in <int>[state.deck.first, state.deck.last]) {
          // The box around the card as it is drawn, turned by 45 degrees (a
          // little less: the corners of that box are empty).
          final r = layout.cards[card]!.rect;
          final reach = (r.width + r.height) / 2 * 0.7 - 4;
          final box = Rect.fromCenter(center: r.center, width: 2 * reach, height: 2 * reach);
          expect(box.left, greaterThanOrEqualTo(0));
          expect(box.right, lessThanOrEqualTo(size.width));
          for (final mine in state.hands[0]) {
            expect(box.overlaps(layout.cards[mine]!.rect), isFalse, reason: 'hand');
          }
          for (final pile in layout.pileRects) {
            expect(box.overlaps(pile), isFalse, reason: 'pile');
          }
          for (final seat in layout.seatRects.values) {
            expect(box.overlaps(seat), isFalse, reason: 'seat');
          }
        }
      });
    }
  }

  for (final size in <Size>[const Size(844, 390), const Size(960, 540), const Size(1280, 720)]) {
    for (final players in <int>[2, 4]) {
      for (var dealer = 0; dealer < players; dealer++) {
        test('deck of dealer $dealer of $players at ${size.width.toInt()}x${size.height.toInt()}', () {
          final state = PastraEngine.newGame(
            rules: const PastraRules(),
            numPlayers: players,
            seed: 3 + dealer,
            firstDealer: dealer,
          );
          final layout = TableLayout.compute(
            size: size,
            state: state,
            selected: null,
            pending: null,
            highlighted: const <int>{},
            scale: TableLayout.scaleFor(size),
          );
          final c = layout.deckRect.center;
          final (right, bottom) = expected[players]![dealer]!;
          expect(c.dx > size.width / 2, right, reason: 'side');
          expect(c.dy > size.height / 2, bottom, reason: 'height');
          // On the cloth.
          expect(layout.deckArea.left, greaterThanOrEqualTo(0));
          expect(layout.deckArea.right, lessThanOrEqualTo(size.width));
          expect(layout.deckArea.top, greaterThanOrEqualTo(0));
          expect(layout.deckArea.bottom, lessThanOrEqualTo(size.height));
          // Clear of the other hands and the piles.
          // (The face-up card under the deck is turned in the top corners;
          // its box is bigger than the card, so the deck itself is checked.)
          for (final r in layout.seatRects.values) {
            expect(layout.deckRect.overlaps(r), isFalse, reason: 'seat $r');
          }
          for (final r in layout.pileRects) {
            expect(layout.deckRect.overlaps(r), isFalse, reason: 'pile $r');
          }
          // Clear of my hand.
          for (final card in state.hands[0]) {
            expect(layout.deckRect.overlaps(layout.cards[card]!.rect), isFalse, reason: 'hand');
          }
        });
      }
    }
  }
}
