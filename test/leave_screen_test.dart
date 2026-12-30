import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastra/ui/leave_screen.dart';

/// A screen that closes by itself (the host closed the table) while the player
/// leaves it, or while a window is open over it.
void main() {
  late BuildContext room;

  Future<NavigatorState> open(WidgetTester tester) async {
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MaterialApp(navigatorKey: navigator, home: const Text('home')));
    navigator.currentState!.push(MaterialPageRoute<void>(builder: (_) => Builder(builder: (context) {
          room = context;
          return const Text('room');
        })));
    await tester.pumpAndSettle();
    return navigator.currentState!;
  }

  testWidgets('it closes', (tester) async {
    await open(tester);
    leaveScreen(room);
    await tester.pumpAndSettle();
    expect(find.text('room'), findsNothing);
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('the player is just leaving: the screen before it stays', (tester) async {
    final navigator = await open(tester);
    navigator.pop();
    await tester.pump(const Duration(milliseconds: 60));
    expect(room.mounted, isTrue, reason: 'still on its way out');
    expect(isLeaving(room), isTrue);
    leaveScreen(room);
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('a window over it goes with it', (tester) async {
    final navigator = await open(tester);
    unawaited(showDialog<void>(context: navigator.context, builder: (_) => const Dialog(child: Text('window'))));
    await tester.pumpAndSettle();
    expect(isLeaving(room), isFalse);
    leaveScreen(room);
    await tester.pumpAndSettle();
    expect(find.text('window'), findsNothing);
    expect(find.text('room'), findsNothing);
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('the game begins under an open window: it takes the place of the room, not of the window', (tester) async {
    final navigator = await open(tester);
    unawaited(showDialog<void>(context: navigator.context, builder: (_) => const Dialog(child: Text('window'))));
    await tester.pumpAndSettle();
    unawaited(replaceScreen(room, MaterialPageRoute<void>(builder: (_) => const Text('game'))));
    await tester.pumpAndSettle();
    expect(find.text('game'), findsOneWidget);
    navigator.pop();
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
  });
}
