import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastra/ui/ege/table_stage.dart';
import 'package:pastra/ui/ege/widgets.dart';
import 'package:pastra/ui/theme.dart';
import 'package:pastra/ui/widgets/playing_card.dart';

void main() {
  test('card pictures are made once and reused', () {
    final a = CardArt.face(5);
    expect(identical(CardArt.face(5), a), isTrue);
    expect(a.width, (PlayingCardView.baseWidth * CardArt.ratio).ceil());
    expect(identical(CardArt.back(CardBackStyle.aegean), CardArt.back(CardBackStyle.aegean)), isTrue);
  });

  // One by one they kept an iPhone standing still for two seconds when a table
  // was opened.
  group('the pictures are made ahead of time', () {
    Future<List<int>> pixels(ui.Image image) async =>
        (await image.toByteData())!.buffer.asUint8List().toList();

    // The largest one of any pixel, of 255 (edges are rounded a little
    // differently elsewhere on a picture).
    int difference(List<int> a, List<int> b) {
      expect(a, hasLength(b.length));
      var most = 0;
      for (var i = 0; i < a.length; i++) {
        most = max(most, (a[i] - b[i]).abs());
      }
      return most;
    }

    test('many at once, and look the same as made one by one', () async {
      CardArt.forget();
      final single = <int, List<int>>{for (final card in <int>[0, 9, 23, 51]) card: await pixels(CardArt.face(card))};
      final back = await pixels(CardArt.back(CardBackStyle.red));
      final edge = await pixels(CardArt.edge());

      CardArt.forget();
      final before = CardArt.drawings;
      await CardArt.prepare(backs: <CardBackStyle>[CardBackStyle.aegean, CardBackStyle.red]);
      expect(CardArt.drawings - before, lessThanOrEqualTo(5));
      expect(CardArt.made, 52 + 2 + 4, reason: 'faces, the blank card and the gold edge, two backs in two ways');
      final after = CardArt.drawings;
      for (final MapEntry(key: card, value: bytes) in single.entries) {
        expect(difference(await pixels(CardArt.face(card)), bytes), lessThanOrEqualTo(16), reason: 'card $card');
      }
      expect(difference(await pixels(CardArt.back(CardBackStyle.red)), back), lessThanOrEqualTo(16));
      expect(difference(await pixels(CardArt.edge()), edge), lessThanOrEqualTo(16));
      expect(CardArt.drawings, after);
    });

    test('only the ones that are missing', () async {
      CardArt.forget();
      final mine = CardArt.face(7);
      await CardArt.prepare(backs: <CardBackStyle>[CardBackStyle.aegean]);
      expect(CardArt.face(7), same(mine));
      final before = CardArt.drawings;
      await CardArt.prepare(backs: <CardBackStyle>[CardBackStyle.aegean]);
      expect(CardArt.drawings, before);
    });

    // Dealt cards leave one after the other: a short pause between two of
    // them is no stillness.
    testWidgets('while nothing moves on the screen', (tester) async {
      Widget box(double width) => Center(
            child: AnimatedContainer(duration: const Duration(milliseconds: 400), width: width, height: 10),
          );
      CardArt.forget();
      final cards = CardArt.drawings;
      final tables = TableCloth.drawings;
      await tester.pumpWidget(box(10));
      await tester.pumpWidget(box(200));
      unawaited(CardArt.prepare(backs: <CardBackStyle>[CardBackStyle.aegean]));
      unawaited(TableCloth.rehearse(TableTheme.green, tester.view));
      while (tester.binding.hasScheduledFrame) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      // A pause of 100 ms, then the next one moves.
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpWidget(box(20));
      for (var t = 0; t < 350; t += 50) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(CardArt.drawings, cards);
      expect(TableCloth.drawings, tables);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      expect(CardArt.drawings, cards + 1);
      expect(TableCloth.drawings, tables + 1);
    });

    testWidgets('and a card that lies face down needs no picture of its face', (tester) async {
      Widget card({required bool up}) => Center(
            child: SizedBox(
              width: 60,
              height: 85,
              child: PlayingCardView(card: 30, faceUp: up, backStyle: CardBackStyle.aegean),
            ),
          );
      CardArt.forget();
      await tester.pumpWidget(card(up: false));
      expect(CardArt.made, 1, reason: 'its back');
      await tester.pumpWidget(card(up: true));
      await tester.pumpAndSettle();
      expect(CardArt.made, 2);
    });
  });

  // On an iPhone every new picture stops the game for a moment (its pixels are
  // read back from the graphics chip), so none may be made for a gold edge.
  testWidgets('every card gets its gold edge from one shared picture', (tester) async {
    Future<Set<Object?>> pictures(int card, {required bool gold}) async {
      await tester.pumpWidget(Center(
        child: SizedBox(width: 60, height: 85, child: PlayingCardView(card: card, faceUp: true, highlighted: gold)),
      ));
      return tester.widgetList<RawImage>(find.byType(RawImage)).map((image) => image.image).toSet();
    }

    final plain = await pictures(9, gold: false);
    final golden = await pictures(9, gold: true);
    expect(golden, containsAll(plain), reason: 'the same face');
    final edge = golden.difference(plain);
    expect(edge, hasLength(1));
    await pictures(10, gold: false);
    final made = CardArt.made;
    expect(await pictures(10, gold: true), containsAll(edge));
    expect(CardArt.made, made);
  });

  // The name plates light up and go dark with every move. A phone prepares a
  // program for every new softness of a shadow, so only the colour may change.
  test('the glow of a name plate fades without changing its blur', () {
    final dark = plateDecoration(radius: 20);
    final lit = plateDecoration(radius: 20, glow: true);
    final blurs = lit.boxShadow!.map((shadow) => shadow.blurRadius).toList();
    expect(lit.boxShadow!.last.color.a, greaterThan(0.2));
    expect(dark.boxShadow!.last.color.a, 0);
    for (final t in <double>[0, 0.25, 0.5, 0.75, 1]) {
      final between = BoxDecoration.lerp(lit, dark, t)!;
      expect(between.boxShadow!.map((shadow) => shadow.blurRadius), blurs, reason: 'at $t');
    }
  });

  testWidgets('a dealt card waits before it turns over', (tester) async {
    Widget card(bool up) => Center(
          child: SizedBox(
            width: 60,
            height: 85,
            child: PlayingCardView(
              card: 7,
              faceUp: up,
              backStyle: CardBackStyle.aegean,
              flipDelay: const Duration(milliseconds: 300),
            ),
          ),
        );
    shown(WidgetTester t) => t.widget<RawImage>(find.byType(RawImage)).image;

    await tester.pumpWidget(card(false));
    expect(shown(tester), same(CardArt.back(CardBackStyle.aegean)));

    await tester.pumpWidget(card(true));
    await tester.pump(const Duration(milliseconds: 200));
    // Still waiting: the back, lying flat.
    expect(shown(tester), same(CardArt.back(CardBackStyle.aegean)));
    expect(find.descendant(of: find.byType(PlayingCardView), matching: find.byType(Transform)), findsNothing);

    await tester.pump(const Duration(milliseconds: 270));
    // Turning: the new side opens out of its edge.
    expect(find.descendant(of: find.byType(PlayingCardView), matching: find.byType(Transform)), findsOneWidget);
    expect(shown(tester), same(CardArt.face(7)));

    await tester.pumpAndSettle();
    expect(shown(tester), same(CardArt.face(7)));
    expect(find.descendant(of: find.byType(PlayingCardView), matching: find.byType(Transform)), findsNothing);
  });
}
