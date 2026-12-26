import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastra/engine/cards.dart';
import 'package:pastra/engine/game_state.dart';
import 'package:pastra/engine/pastra_ai.dart';
import 'package:pastra/engine/pastra_engine.dart';
import 'package:pastra/engine/rules.dart';
import 'package:pastra/game/app_settings.dart';
import 'package:pastra/game/game_controller.dart';
import 'package:pastra/game/seats.dart';
import 'package:pastra/l10n/strings.dart';
import 'package:pastra/online/room_session.dart';
import 'package:pastra/ui/ege/fly_card.dart';
import 'package:pastra/ui/screens/game_screen.dart';
import 'package:pastra/ui/table_layout.dart';
import 'package:pastra/ui/theme.dart';
import 'package:pastra/ui/widgets/font_warmup.dart';
import 'package:pastra/ui/widgets/pastra_title.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A pastra: the cards stay in the middle while it is celebrated, the gold
/// words burst exactly over them, and only then they go to the pile.
void main() {
  /// It is [seat]'s turn, one card lies in the middle and [seat] holds the
  /// card that takes it.
  ({GameState state, int card, int lying}) almostPastra({int players = 2, int seat = 0}) {
    final state = PastraEngine.newGame(
      rules: const PastraRules(),
      numPlayers: players,
      seed: 5,
      firstDealer: (seat - 1 + players) % players,
    );
    for (final card in state.hands[seat]) {
      if (Cards.isJack(card)) continue;
      final twin = state.deck.where((c) => Cards.rank(c) == Cards.rank(card) && !state.exposed.contains(c));
      if (twin.isEmpty) continue;
      final lying = twin.first;
      state.deck.remove(lying);
      state.deck.insertAll(state.exposed.length, state.table);
      state.table = <int>[lying];
      return (state: state, card: card, lying: lying);
    }
    throw StateError('no pair');
  }

  Future<AppSettings> settingsWith({bool fast = false, String language = 'en'}) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'language': language,
      'sound': false,
      'haptics': false,
      'tutorialDone': true,
      'turnSeconds': 0,
      'fastAnimations': fast,
    });
    return AppSettings.load();
  }

  Future<void> pump(WidgetTester tester, int ms) async {
    for (var t = 0; t < ms; t += 50) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  group('the game waits for it', () {
    testWidgets('the cards are held in the middle, then the next player plays', (tester) async {
      final s = almostPastra();
      final c = GameController(
        settings: await settingsWith(),
        seats: SeatInfo.lineup(2, AiLevel.medium),
        state: s.state,
      );
      c.playCard(s.card);
      await pump(tester, 500);
      expect(c.pastraEvent, isNotNull);
      expect(c.state.piles[0], containsAll(<int>[s.card, s.lying]), reason: 'they count at once');
      expect(c.held?.captured, <int>[s.lying]);
      expect(c.held?.card, s.card);
      await pump(tester, 1000);
      expect(c.held, isNotNull, reason: 'still celebrating');
      expect(c.botThinking, isFalse);
      expect(c.state.table, isEmpty, reason: 'nobody plays onto it');
      await pump(tester, 350);
      expect(c.held, isNull);
      await pump(tester, 300);
      expect(c.pastraEvent, isNull);
      await pump(tester, 3000);
      expect(c.state.hands[1].length, lessThan(6), reason: 'the game goes on');
      c.dispose();
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('a capture that is no pastra is not held', (tester) async {
      final s = almostPastra();
      s.state.table.insert(0, s.state.deck.removeAt(s.state.deck.length - 1));
      final c = GameController(
        settings: await settingsWith(),
        seats: SeatInfo.lineup(2, AiLevel.medium),
        state: s.state,
      );
      c.playCard(s.card);
      await pump(tester, 450);
      expect(c.state.table, isEmpty);
      expect(c.pastraEvent, isNull);
      expect(c.held, isNull);
      c.dispose();
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('an online guest sees the same and gets the turn after it', (tester) async {
      // The host (seat 0) makes the pastra; the guest is on seat 1.
      final s = almostPastra();
      const seats = <SeatInfo>[SeatInfo.human(), SeatInfo.remote('Eleni')];
      final host = GameController(settings: await settingsWith(), seats: seats, state: s.state);
      Object? raw(int v) => jsonDecode(jsonEncode(hostViews(host, v)[1]));
      final first = readHostView(raw(1), 0)!;
      final guest = GameController(
        settings: await settingsWith(),
        seats: const <SeatInfo>[SeatInfo.human(), SeatInfo.remote('Ali')],
        state: first.state,
        isGuest: true,
      );
      guest.applyHostView(first.state, translateHostEvent(first.events, 1, 2));
      await pump(tester, 3000);
      expect(guest.held, isNull);
      final turn = guest.turnId;

      host.playCard(s.card);
      await pump(tester, 500);
      final view = readHostView(raw(2), 1)!;
      expect(view.state.table, isEmpty);
      guest.applyHostView(view.state, translateHostEvent(view.events, 1, 2));
      await pump(tester, 600);
      expect(guest.pastraEvent?.seat, 1);
      expect(guest.held?.captured, <int>[s.lying]);
      expect(guest.held?.card, s.card);
      expect(guest.isHumanTurn, isFalse, reason: 'not while the cards still lie there');
      expect(guest.turnId, turn, reason: 'the countdown starts after it');
      await pump(tester, 1500);
      expect(guest.held, isNull);
      expect(guest.isHumanTurn, isTrue);
      expect(guest.turnId, turn + 1);
      host.dispose();
      guest.dispose();
      await tester.pump(const Duration(seconds: 5));
    });
  });

  group('held cards', () {
    const size = Size(1280, 720);
    TableLayout layout(GameState state, {PendingPlay? pending, PendingPlay? held}) => TableLayout.compute(
          size: size,
          state: state,
          selected: null,
          pending: pending,
          held: held,
          highlighted: const <int>{},
          scale: TableLayout.scaleFor(size),
        );

    test('the two cards of a pastra grow and open like a fan in the same place', () {
      final s = almostPastra();
      final play = PendingPlay(0, s.card, <int>[s.lying]);
      final before = layout(s.state, pending: play);
      PastraEngine.applyMove(s.state, s.card);
      final after = layout(s.state, held: play);
      final was = before.cards[s.lying]!.rect;
      final mine = after.cards[s.card]!, lying = after.cards[s.lying]!;
      expect(mine.faceUp && lying.faceUp, isTrue);
      expect(mine.rect.width, greaterThan(was.width * 1.1));
      expect((mine.rect.expandToInclude(lying.rect).center - was.center).distance, lessThan(was.width * 0.05));
      expect(mine.rect.left - lying.rect.left, greaterThan(mine.rect.width * 0.5), reason: 'both are seen');
      // Afterwards they are on the pile.
      final gone = layout(s.state);
      expect((gone.cards[s.lying]!.rect.center - gone.pileRects[0].center).distance, lessThan(60));
    });

    test('several cards taken at once stay where they lay', () {
      final s = almostPastra();
      final other = s.state.deck.removeLast();
      s.state.table.add(other);
      final play = PendingPlay(0, s.card, List<int>.of(s.state.table));
      final before = layout(s.state, pending: play);
      s.state.piles[0].addAll(s.state.table);
      s.state.table = <int>[];
      final after = layout(s.state, held: play);
      for (final card in play.captured) {
        expect(after.cards[card]!.rect, before.cards[card]!.rect);
      }
    });
  });

  for (final size in const <Size>[Size(844, 390), Size(960, 540), Size(1280, 720), Size(390, 760)]) {
    for (final players in <int>[2, 4]) {
      testWidgets('the words burst exactly over the cards ($players players, $size)', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final settings = await settingsWith();
        final s = almostPastra(players: players);
        final c = GameController(settings: settings, seats: SeatInfo.lineup(players, AiLevel.medium), state: s.state);
        await tester.pumpWidget(SettingsScope(
          settings: settings,
          child: MaterialApp(theme: buildPastraTheme(), home: GameScreen(controller: c)),
        ));
        await pump(tester, 1000);
        c.playCard(s.card);
        await pump(tester, 1100);

        Rect place(int card) => tester.getRect(find.byKey(ValueKey<int>(card)).first);
        expect(find.byType(FlyCard), findsWidgets);
        final cards = place(s.card).expandToInclude(place(s.lying));
        final title = tester.state<PastraTitleState>(find.byType(PastraTitle));
        final box = tester.renderObject<RenderBox>(find.byType(PastraTitle));
        final words = MatrixUtils.transformRect(box.getTransformTo(null), title.wordsRect);
        expect((words.center - cards.center).distance, lessThan(cards.height * 0.12));
        expect(words.width, greaterThan(cards.width));
        expect(words.left, greaterThanOrEqualTo(0));
        expect(words.right, lessThanOrEqualTo(size.width));

        await pump(tester, 1200);
        expect(find.byType(PastraTitle), findsNothing);
        expect((place(s.lying).center - cards.center).distance, greaterThan(cards.width / 2), reason: 'on the pile now');
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 5));
      });
    }
  }

  group('the gold words', () {
    testWidgets('are drawn ahead of time while I think, so a pastra does not hold the game up', (tester) async {
      PastraArt.forget();
      tester.view.physicalSize = const Size(960, 540);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final settings = await settingsWith();
      final s = almostPastra();
      final c = GameController(settings: settings, seats: SeatInfo.lineup(2, AiLevel.medium), state: s.state);
      await tester.pumpWidget(SettingsScope(
        settings: settings,
        child: MaterialApp(theme: buildPastraTheme(), home: GameScreen(controller: c)),
      ));
      expect(PastraArt.kept, isEmpty, reason: 'not while the table opens');
      await pump(tester, 4000);
      expect(c.isHumanTurn, isTrue);
      final ready = PastraArt.kept;
      expect(ready, hasLength(4), reason: 'mine and theirs, with and without a jack');
      c.playCard(s.card);
      await pump(tester, 800);
      expect(find.byType(PastraTitle), findsOneWidget);
      expect(PastraArt.kept.toSet(), ready.toSet(), reason: 'nothing new had to be drawn');
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('their letters are fetched ahead of time on the web', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: FontWarmup()));
      final text = tester.widget<Text>(find.byType(Text, skipOffstage: false)).data!;
      for (final lang in <String>['ar', 'zh']) {
        expect(text, contains(Strings(lang).jackPastraBanner));
        expect(text, contains(Strings(lang).pastraBanner));
      }
    });

    test('bend like a rainbow in every language and stay within their width', () {
      for (final language in AppSettings.languages) {
        final s = Strings(language);
        for (final word in <String>[s.pastraBanner, s.jackPastraBanner]) {
          final art = PastraArt.make(word: word, points: 20, sharpness: 0.4, rtl: language == 'ar');
          expect(art.arch, greaterThan(30), reason: '$language $word: the ends hang lower than the middle');
          expect(art.words.width, lessThanOrEqualTo(PastraArt.maxWidth), reason: '$language $word');
          expect(art.image.width, greaterThan(100));
          art.dispose();
        }
      }
    });

    test('every confetti piece is on the sheet', () async {
      final bytes = File('assets/fx/confetti.webp').readAsBytesSync();
      final image = (await (await ui.instantiateImageCodec(bytes)).getNextFrame()).image;
      final sheet = Offset.zero & Size(image.width.toDouble(), image.height.toDouble());
      expect(pastraConfetti.length, greaterThan(30));
      for (final p in pastraConfetti) {
        expect(sheet.expandToInclude(p.on), sheet);
      }
    });
  });
}
