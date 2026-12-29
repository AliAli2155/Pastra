import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastra/ui/widgets/keyboard_shift.dart';

/// A browser does not tell the game about the keyboard of the phone, it only
/// lies over it: the game moves up until the field one types in can be seen.
void main() {
  const screen = Size(844, 337);
  late ValueNotifier<double> keyboard;

  Future<void> show(WidgetTester tester, {required double top}) async {
    keyboard = ValueNotifier<double>(0);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = screen;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: KeyboardShift(
        keyboard: keyboard,
        child: Scaffold(
          body: Stack(children: <Widget>[
            Positioned(top: top, left: 200, width: 300, height: 46, child: const TextField(key: Key('field'))),
            const Positioned(top: 4, left: 0, width: 100, height: 40, child: TextField(key: Key('other'))),
          ]),
        ),
      ),
    ));
  }

  Rect field(WidgetTester tester, [String key = 'field']) => tester.getRect(find.byKey(Key(key)));

  for (final height in <double>[215, 260]) {
    testWidgets('a field under a keyboard of ${height.round()} comes up over it, and goes back', (tester) async {
      await show(tester, top: 220);
      await tester.tap(find.byKey(const Key('field')));
      keyboard.value = height;
      await tester.pumpAndSettle();
      final seen = field(tester);
      expect(seen.bottom, lessThanOrEqualTo(screen.height - height - 6));
      expect(seen.top, greaterThanOrEqualTo(0));
      // It still takes what is typed and tapped.
      await tester.enterText(find.byKey(const Key('field')), 'Eleni #1234');
      await tester.tapAt(seen.center);
      await tester.pumpAndSettle();
      expect(find.text('Eleni #1234'), findsOneWidget);
      keyboard.value = 0;
      await tester.pumpAndSettle();
      expect(field(tester).top, 220);
    });
  }

  testWidgets('a field that can be seen anyway stays where it is', (tester) async {
    await show(tester, top: 40);
    await tester.tap(find.byKey(const Key('field')));
    keyboard.value = 200;
    await tester.pumpAndSettle();
    expect(field(tester).top, 40);
  });

  testWidgets('from one field to the other', (tester) async {
    await show(tester, top: 220);
    await tester.tap(find.byKey(const Key('field')));
    keyboard.value = 215;
    await tester.pumpAndSettle();
    expect(field(tester).top, lessThan(100));
    tester.widget<TextField>(find.byKey(const Key('other'))).onTap?.call();
    await tester.showKeyboard(find.byKey(const Key('other')));
    await tester.pumpAndSettle();
    expect(field(tester, 'other').top, 4);
  });
}
