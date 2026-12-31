# Pastra (Πάστρα)

**English** · [Ελληνικά](README.el.md)

**Pastra** is the Greek fishing card game, built with Flutter. Play it free in the browser, on a
phone, tablet or computer: **<https://pastragame.com/>**

There is nothing to install and no account to create. The Android, iOS and Windows apps are built
from the same source code.

The game speaks English, Greek, Turkish, German, French, Spanish, Italian, Portuguese, Russian,
Bulgarian, Arabic and Chinese.

## Rules

One pack of 52 cards, for two players or for four in teams of two (partners sit opposite each
other). There are two games to choose from. The full rules with examples and tips are on
[pastragame.com](https://pastragame.com/rules.html).

### Pile (Στοίβα)

The Greek game, close to Xeri (Ξερή), and the default.

- **Dealing:** everybody gets 6 cards. Four cards are opened side by side in the middle; the
  rightmost one is the top card. When the first card is played they become one pile, and from then
  on only the top card is visible.
- **Bottom card:** the card at the bottom of the deck is turned face up and stays under the deck.
  Everybody knows it, and the dealer gets it with the last deal.
- **Jacks at the start:** a jack may not be the top card. It goes face up under the deck and another
  card is opened. If the bottom card is a jack, the next card is turned up beside it. The dealer
  gets all of these cards.
- **Capturing:** a card of the same rank as the top card, or any jack, takes the whole pile. Any
  other card stays on top.
- **Pastra:** taking a single card with a card of the same rank is worth 10 points, a jack on a lone
  jack 20. A jack on any other single card is not a pastra, nor is the last card of the round.
- The first side to reach **151 points** wins.

### Sums (Αθροίσματα)

The game played in Cyprus.

- **Dealing:** everybody gets 4 cards and four cards lie open on the table. A jack among them goes
  back into the deck and is replaced.
- **Capturing:** an ace to ten takes the equal cards and every group that adds up to it (an 8 takes
  8, 5+3 and 6+A+A together). Queens and kings take only their own rank. A jack takes the whole
  table.
- **Pastra:** clearing the table with any card except a jack is worth 10 points, and so is a jack on
  a lone jack.
- The first side to reach **101 points** wins.

### In both games

| Captured | Points |
| --- | ---: |
| 10 of diamonds ♦ | 3 |
| 2 of clubs ♣ | 2 |
| Each ace | 1 |
| Each jack | 1 |
| Most cards (nobody on a 26–26 tie) | 3 |

- That is 16 points a round, plus the pastras.
- **Jacks on an empty table:** a jack may be played there only with another jack in the hand, or as
  the last card of the hand.
- What is left on the table at the end of a round goes to the side that captured last.
- **Four of a kind** in one hand voids the deal only in the first deal of a round: the cards are
  shown and the same dealer deals again. In the later deals the game simply goes on.
- The target score (51 / 101 / 151 / 251), 4 or 6 cards per deal, the points for a jack on a jack,
  what counts as a pastra and the time per move can be changed before a game.

## Features

**Playing**

- Against the computer, one against one or two against two, on six levels from *Beginner* to
  *Master*. The computer never cheats: it only uses what a player at the table can see.
- Online with friends (a 4-digit code or an invite link) or with others (open tables, quick match).
  Empty seats are played by the computer, and a player who loses the connection can come back.
- An offline tournament with 8 players and three knockout rounds, and online tournaments all day.
- Drag a card to the middle or tap it twice; the cards it would capture light up.
- A turn timer (10 / 15 / 20 / 30 seconds or off). When it runs out, a card is played for you.
- The game is saved after every move, so you can go on later.

**Learning**

- The first game is guided, and *Training* repeats it at any time.
- A hint button in games against the computer, and a game review that lists the captures and pastras
  you missed.
- Statistics and a match history with the last 20 games.

**Progress**

- 30 levels that unlock table colours, card backs, avatar frames and titles.
- Three new daily quests every day, 30 achievements and a monthly season with badges.

**Friends**

- Every player has a name and a code, such as *Player #1270*. Friends are added with a request that
  the other player accepts or declines.
- Invitations to a private table, quick chat with ready-made messages (no free text) and a rematch
  with one tap.

A system of chips, diamonds and a store is in the code but switched off in the published game
(`--dart-define=PASTRA_ECONOMY=true` turns it on). Chips have no cash value.

## Getting started

You need the [Flutter SDK](https://docs.flutter.dev/get-started/install).

```
flutter pub get
flutter analyze
flutter test
flutter run -d chrome     # or another device from: flutter devices
```

`setup.sh` (macOS, Linux) and `setup.bat` (Windows) prepare a new computer and run the tests.

### Web

```
flutter build web --release --wasm
```

Browsers that support it run the faster WebAssembly build; the others get the JavaScript build that
lies next to it. The workflow `.github/workflows/web-pages.yml` builds the site and publishes it on
Cloudflare on every push to `main`.

To try the game on a phone in the same Wi-Fi, start a server and open the address of your computer
with port 8080 on the phone:

```
flutter run -d web-server --release --web-hostname 0.0.0.0 --web-port 8080
```

On an iPhone, **Share → Add to Home Screen** opens the game full screen like an app.

### Android

```
flutter build apk --release
```

The file is `build/app/outputs/flutter-apk/app-release.apk`. To build it on GitHub instead, copy
`tool/ci/android-apk.yml` to `.github/workflows/`.

### Windows

Install Visual Studio 2022 with **Desktop development with C++** and run `windows_exe.bat`. It
creates the `windows` folder, builds the game and writes `Pastra-Windows.zip`.

## Online play

Online play uses Firebase: Anonymous Authentication and the Realtime Database (the free plan is
enough). There is no game server. The player who opens a room, the host, runs the game; the others
get only what they may see and send their moves to the host. So a host could cheat in theory, and
the game ends when the host leaves.

**Online tournaments:** a *Quick cup* every 15 minutes (one against one, to 51 points), a *Classic
cup* every 30 minutes (to 101), a *Team cup* at a quarter past and a quarter to every hour (two
against two, to 51) and a *Friends cup* that a player creates and shares with a 5-digit code. Except
in the team cup, players may choose teams and another target score. The cups are played as knockouts
of 8, and free places are filled by the computer. A player who is not there
90 seconds after a match is ready loses it.

**Leaderboard:** the database rules let points grow only in believable steps, and nobody can write
the score of another player. It is still meant for fun. Players can leave it in the settings.

To use your own Firebase project:

1. Create a project, enable the **Anonymous** sign-in and create a Realtime Database. `us-central1`
   worked well for us; a database in `europe-west1` never answered.
2. Connect the app and publish the database rules:

   ```
   flutterfire configure
   firebase deploy --only database
   ```

3. Add your own domain under **Authentication → Settings → Authorized domains**.

## Project structure

```
lib/
  engine/     the rules of the game and the computer players (pure Dart, no Flutter)
  game/       game flow, settings, levels, quests, achievements, seasons, tournament
  online/     Firebase: rooms, open tables, tournaments, friends, leaderboard
  l10n/       the texts in 12 languages
  ui/         screens, table, cards and effects
web/          the web app and the written pages (rules, about, privacy)
test/         tests for the rules, the computer players, the texts and every screen
tool/         helpers: texts, sounds, checks for CI
```

### Texts

`lib/l10n/translations.dart` is edited by hand. The other texts are written in `tool/l10n/` and
turned into Dart files by the script they are in:

| Script | Texts |
| --- | --- |
| `tool/l10n/progress.py` | levels, quests, seasons |
| `tool/l10n/shop.py` | store |
| `tool/l10n/social.py` | friends, invitations, chat, training, game review |

A test checks that every language has every text.

## Contributing

Found a mistake, or do you play by other rules at home? Open an
[issue](https://github.com/AliAli2155/Pastra/issues). Commit messages are in English and in the
imperative ("Add online lobby").

## Credits

Made by A. Ali. Sounds by [Kenney](https://kenney.nl) (CC0). Fonts: Outfit and Manrope (SIL Open
Font License).
