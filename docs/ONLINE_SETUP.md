# Online play: setting up Firebase

Online play uses the Firebase **Realtime Database** and **Anonymous Auth** (the free Spark plan, no
credit card). The player who opens a room runs the game; the guests only send their moves and receive
what they may see.

## 1. The Firebase project
1. https://console.firebase.google.com → **Add project** (for example `pastra-online`). Analytics is not
   needed.
2. **Build → Authentication → Get started → Sign-in method → Anonymous → Enable**.
3. **Build → Realtime Database → Create database**. Location: **United States `us-central1`** (a database
   in europe-west1 never answered, us-central1 worked without problems). Start in **locked mode**.
4. Realtime Database → **Rules**: paste the content of `database.rules.json` → **Publish**.

## 2. Connect the app (on a Mac, in the project folder)
```bash
flutter pub add firebase_core firebase_auth firebase_database
dart pub global activate flutterfire_cli
npm install -g firebase-tools      # no npm yet: brew install node
firebase login
flutterfire configure              # choose the project; tick android + web (+ ios)
flutter pub get
```
`flutterfire configure` **overwrites** `lib/firebase_options.dart` with the values of your project. As the
Realtime Database already exists (step 1.3), its `databaseURL` is written too.

## 3. The web version on GitHub Pages
`flutterfire configure` also registers the web app, nothing else is needed. Add `pastragame.com` and
`aliali2155.github.io` (or your own address) under Authentication → Settings → **Authorized domains**.

## 4. Try it
Run `flutter run -d chrome` on the Mac, open an online room and note its code. Join with the code in a
second window (a private one, or on a phone).

## Known limits
- When the host leaves, the game ends (the guests are told so).
- The host runs the game and could cheat in theory. That is fine for games among friends.
- The room is deleted when the host leaves. The code of a room that was left half way (the host lost the
  connection, or a rematch moved on) can be used again after a day. The current `database.rules.json` must
  be published for this.
- The list of open tables and the quick match use the `lobby` node. After a change of the rules file,
  publish it again with `firebase deploy --only database`, or paste it under Rules in the console.
- Scheduled online tournaments use the `cups` node (registrations, results, who is there). Their match
  rooms are in `rooms`, with names like `c...r0m1`.
- The leaderboard uses the `leaderboard` node (in the same rules file, with an index on `xp`). Everybody
  can write only their own row, and it is deleted when a player turns the leaderboard off in the settings.
  If the rules are not published, rooms still work, but they are not listed and the quick match opens a
  table and waits.
