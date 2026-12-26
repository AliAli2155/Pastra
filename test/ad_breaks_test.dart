import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastra/engine/game_state.dart';
import 'package:pastra/engine/pastra_ai.dart';
import 'package:pastra/engine/pastra_engine.dart';
import 'package:pastra/engine/rules.dart';
import 'package:pastra/game/ad_breaks.dart';
import 'package:pastra/game/app_settings.dart';
import 'package:pastra/game/game_controller.dart';
import 'package:pastra/game/seats.dart';
import 'package:pastra/ui/fx/fx.dart';
import 'package:pastra/ui/screens/game_screen.dart';
import 'package:pastra/ui/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Full-screen ads come only between two games, and never hold the game up.
void main() {
  Fx.forceLow();
  final noon = DateTime(2027, 1, 1, 12);

  group('when an ad may come', () {
    bool due({int games = 5, bool tournament = false, Duration? since}) => AdBreaks.due(
        gamesPlayed: games, tournament: tournament, now: noon, last: since == null ? null : noon.subtract(since));

    test('after a finished game', () => expect(due(), isTrue));
    test('not after the very first game', () {
      expect(due(games: 1), isFalse);
      expect(due(games: 2), isTrue);
    });
    test('not in a tournament', () => expect(due(tournament: true), isFalse));
    test('not twice within a few minutes', () {
      expect(due(since: const Duration(minutes: 2)), isFalse);
      expect(due(since: const Duration(minutes: 3)), isTrue);
    });
  });

  group('at the end of a game', () {
    late List<Completer<bool>> ads;

    setUp(() {
      ads = <Completer<bool>>[];
      AdBreaks.reset();
      AdBreaks.presenter = () {
        ads.add(Completer<bool>());
        return ads.last.future;
      };
    });
    tearDown(AdBreaks.reset);

    /// The table with a finished game, opened from a first page ("lobby").
    Future<void> finished(WidgetTester tester, {int games = 5, bool tournament = false}) async {
      tester.view.physicalSize = const Size(960, 540);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues(
          <String, Object>{'language': 'en', 'sound': false, 'tutorialDone': true, 'gamesPlayed': games});
      final settings = await AppSettings.load();
      final controller = GameController(
        settings: settings,
        seats: SeatInfo.lineup(2, AiLevel.easy),
        tournament: tournament,
        state: PastraEngine.newGame(rules: PastraRules.pileDefaults, numPlayers: 2, seed: 7)
          ..phase = GamePhase.gameOver
          ..winner = 1
          ..scores = <int>[24, 164],
      );
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(SettingsScope(
        settings: settings,
        child: MaterialApp(theme: buildPastraTheme(), navigatorKey: navigator, home: const Text('lobby')),
      ));
      unawaited(navigator.currentState!.push(MaterialPageRoute<void>(builder: (_) => GameScreen(controller: controller))));
      await tester.pumpAndSettle();
    }

    testWidgets('"Main menu" goes on when the ad is over', (tester) async {
      await finished(tester);
      await tester.tap(find.text('Main menu'));
      await tester.pumpAndSettle();
      expect(ads, hasLength(1));
      expect(find.text('lobby'), findsNothing);
      // A second tap meanwhile asks for nothing more.
      await tester.tap(find.text('Main menu'));
      await tester.pumpAndSettle();
      expect(ads, hasLength(1));
      ads.single.complete(true);
      await tester.pumpAndSettle();
      expect(find.text('lobby'), findsOneWidget);
    });

    testWidgets('"Play again" deals only after the ad', (tester) async {
      await finished(tester);
      await tester.tap(find.text('Play again'));
      await tester.pump(const Duration(seconds: 1));
      expect(ads, hasLength(1));
      expect(find.text('Play again'), findsOneWidget);
      ads.single.complete(true);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Play again'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 30));
    });

    testWidgets('no ad after the first game', (tester) async {
      await finished(tester, games: 1);
      await tester.tap(find.text('Main menu'));
      await tester.pumpAndSettle();
      expect(ads, isEmpty);
      expect(find.text('lobby'), findsOneWidget);
    });

    test('only an ad that was really shown starts the pause', () async {
      Future<void> game() => AdBreaks.afterGame(gamesPlayed: 5, tournament: false, sound: true);
      unawaited(game());
      ads.last.complete(false);
      await Future<void>.delayed(Duration.zero);
      unawaited(game());
      expect(ads, hasLength(2));
      ads.last.complete(true);
      await Future<void>.delayed(Duration.zero);
      await game();
      expect(ads, hasLength(2));
    });

    test('without ads the game just goes on', () async {
      AdBreaks.presenter = null;
      await AdBreaks.afterGame(gamesPlayed: 5, tournament: false, sound: true);
      expect(ads, isEmpty);
    });
  });
}
