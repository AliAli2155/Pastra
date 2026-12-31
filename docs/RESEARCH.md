# Pastra (Πάστρα): research notes

## The name and where the game comes from

- In Greek **πάστρα** means "cleanliness" (*παστρεύω* = to clean). In the card game, clearing the table
  in one move is also called a "πάστρα".
- A Greek dictionary describes it as a variant of κοντσίνα in which the jack (βαλές) takes all the open
  cards on the table. So Pastra has the same base as **Κοντσίνα / Κολτσίνα**, a fishing game with sums;
  the difference is the jack that sweeps the table.
- In Cyprus the same game is played as "Ππάστρα". Its scoring is exactly that of the Levantine game
  **Basra**: ace 1, jack 1, 2 of clubs 2, 10 of diamonds 3, most cards 3.
- The Greek **Ξερή** (Xeri) is a game with *one pile*: the cards are played on top of each other. It is
  the default of the app (see below). The Cypriot Pastra with sums can be chosen in the game rules.

Greek card names: Κούπα ♥ (hearts), Καρό ♦ (diamonds), **Σπαθί ♣ (clubs)**, **Μπαστούνι ♠ (spades)**;
Άσσος (ace), Βαλές (jack), Ντάμα (queen), Ρήγας (king). "Καλό δυάρι" = 2 σπαθί (2♣), "καλό δεκάρι" =
10 καρό (10♦).

## The default game: Στοίβα (in the style of the Greek Ξερή)

Sources: Pagat "Xeri (Ξερή)" and GameRules "4 player Xeri".

1. The **bottom card** of the deck lies face up under the deck. With the last deal it goes to the
   dealer. Everybody gets **6 cards**. **Four cards** are opened in the middle and the rightmost one is
   the top card. A jack there goes face up under the deck and another card is opened. (This is the local
   rule as Ali plays it; on Pagat the cards are dealt again instead.)
2. A card of the **same rank** as the top card, or a **jack**, takes the whole pile. Any other card
   covers the pile. Nothing is added up.
3. **Ξερή (pastra):** taking a single card with a card of the same rank is worth **10 points**, a jack
   on a lone jack **20** (variant: 25). A jack on any other single card does not count (variant: it
   does). The last card of a round does not make a pastra (Pagat's variant "no xeri with dealer's last
   card").
4. When the hands are empty, 6 cards each are dealt again. At the end of the round the rest of the pile
   goes to the side that captured last.
5. Points: the app counts both games in the same way, 16 points a round plus the pastras (most cards 3,
   each ace 1, each jack 1, 2♣ 2, 10♦ 3). Pagat's Xeri counts 25: most cards 3, one for every A, K, Q, J
   and 10, one more for 10♦ and one for 2♣. The target is **151**.
6. In the app the four opening cards lie side by side and become one pile when the first card is played.
   The cards below the top one are drawn blank. The computer players know only what a player could have
   seen, but they remember every card.

An early simulation, still with the 25-point count (two / four players): the hard computer beat the
medium one in 64 % / 60 % of the games and the easy one in 98 % / 99 %. A game took about 6 rounds to
151, with about 1.5 ξερές per round.

## The other game: Αθροίσματα (the Cypriot Pastra with sums)

1. A pack of 52 cards, no jokers. Two players, or four in two teams (partners sit opposite each other
   and count their cards together).
2. Everybody gets 4 cards (6 can be set) and four cards lie open side by side on the table. A jack
   among them is put back into the deck and replaced.
3. On your turn you play one card:
   - **Ace to 10 (the ace counts 1):** takes the cards of the same value and every group that adds up to
     it (an 8 takes 8, 5+3 and 6+A+A at once). If it can capture, it must, and it takes as many cards as
     possible.
   - **Queen, king:** take only their own rank and are never added up.
   - **Jack:** takes the whole table. On an empty table it stays there (see below for when it may go).
   - A card that takes nothing stays open on the table.
4. **Pastra:** clearing the table with any card except a jack is worth **10 points**. A jack on a lone
   jack gives 10 by default (0 / 10 / 20 can be set).
5. When the hands are empty, new cards are dealt from the deck, none to the table. When the deck is
   finished, the cards left on the table go to the side that captured last (not a pastra).
6. Points: most cards 3 (nobody on a 26–26 tie), each ace 1, each jack 1, 2♣ 2, 10♦ 3. That is 16 plus
   the pastras.
7. The first side to reach 101 wins (another target can be set). If both pass it in the same round and
   are level, another round is played. The deal moves on every round.

In both games a jack may go to an empty table only with a second jack in the hand, or as the last card
of the hand. (The local rule as Ali plays it, since 31 December 2026.)

In both games these can be changed: target score, 4 or 6 cards per deal, whether a jack that sweeps
scores a pastra, the points for a jack on a jack, and whether the last card can make a pastra.

## Sources

- [Pagat: Kontsina](https://www.pagat.com/fishing/kontsina.html)
- [Pagat: Xeri](https://pagat.com/fishing/xeri.html)
- [GameRules: 4 player Xeri](https://gamerules.com/rules/4-player-xeri/)
- [Farsharotu: Rules for the card game Xeri](https://farsharotu.org/rules-for-the-card-game-xeri/)
- [Pagat: Basra](https://www.pagat.com/fishing/basra.html)
- [Wikipedia: Bastra](https://en.wikipedia.org/wiki/Bastra)
- [ΠΑΙΧΝΙΔΙΑ ΜΕ ΤΡΑΠΟΥΛΑ: Κολτσίνα (Κολιτσίνα - Κοντσίνα - Πάστρα)](https://cardgamesgr.blogspot.com/2014/04/blog-post.html) (with a comment about Cyprus)
- [Ρεμπέτικο Φόρουμ: discussion of the word "πάστρα"](https://rembetiko.gr/t/%CF%83%CF%85%CE%B6%CE%AE%CF%84%CE%B7%CF%83%CE%B7-%CE%B3%CE%B9%CE%B1-%CF%84%CE%BF-%CE%BB%CE%AE%CE%BC%CE%BC%CE%B1-%CF%80%CE%AC%CF%83%CF%84%CF%81%CE%B1/49523)
- [Kamini.gr: the meaning of "πάστρα"](https://www.kamini.gr/lexi-pastra/)
- [ipy.gr: Κολλιτσίνα](https://ipy.gr/2018/10/11/%CE%BA%CE%BF%CE%BB%CE%B9%CF%84%CF%83%CE%AF%CE%BD%CE%B1/)
- [Gambiter: Greek card games](https://gambiter.com/cards/national/greece.html)
