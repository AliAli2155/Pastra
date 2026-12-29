import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastra/game/app_settings.dart';
import 'package:pastra/online/room_session.dart';
import 'package:pastra/ui/fx/fx.dart';
import 'package:pastra/ui/screens/online_screen.dart';
import 'package:pastra/ui/table_layout.dart';
import 'package:pastra/ui/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Choosing seats in the waiting room of a 2v2 table.
void main() {
  Fx.forceLow();

  const ali = RoomSeat(uid: 'host', name: 'Ali', online: true);
  const eleni = RoomSeat(uid: 'u1', name: 'Eleni', online: true);
  const nikos = RoomSeat(uid: 'u2', name: 'Nikos', online: true);

  group('a guest follows their seat', () {
    test('stays where they are while it is theirs', () {
      // Moving themselves: for a moment on both seats.
      expect(followSeat(const <RoomSeat>[ali, eleni, RoomSeat(), eleni], 'u1', 3), 3);
    });
    test('follows the host who moved them', () {
      expect(followSeat(const <RoomSeat>[ali, RoomSeat(), eleni, RoomSeat()], 'u1', 1), 2);
    });
    test('keeps the seat while they are nowhere', () {
      expect(followSeat(const <RoomSeat>[ali, RoomSeat(), RoomSeat(), RoomSeat()], 'u1', 1), 1);
    });
  });

  group('the host moves players', () {
    final a = <String, dynamic>{'uid': 'u1', 'name': 'Eleni', 'online': true};
    final b = <String, dynamic>{'uid': 'u2', 'name': 'Nikos', 'online': true};
    test('to a free seat', () {
      expect(seatMoveUpdate(a, null, 1, 2), <String, Object?>{'s2': a, 's1': null});
    });
    test('or swaps two players', () {
      expect(seatMoveUpdate(a, b, 1, 3), <String, Object?>{'s3': a, 's1': b});
    });
    test('nothing to move, nothing written', () {
      expect(seatMoveUpdate(null, null, 1, 2), isEmpty);
    });
  });

  Future<void> show(WidgetTester tester, Widget row) async {
    SharedPreferences.setMockInitialValues(<String, Object>{'language': 'en'});
    final settings = await AppSettings.load();
    await tester.pumpWidget(SettingsScope(
      settings: settings,
      child: MaterialApp(theme: buildPastraTheme(), home: Scaffold(body: Center(child: SizedBox(width: 420, child: row)))),
    ));
  }

  const room = RoomInfo(exists: true, players: 4, seats: <RoomSeat>[ali, eleni, RoomSeat(), nikos]);

  Offset at(WidgetTester tester, int seat) => tester.getCenter(find.byKey(ValueKey<String>('seat-$seat')));

  testWidgets('everybody sits round the table where they will in the game', (tester) async {
    await show(tester, const RoomSeatMap(info: room, mySeat: 0));
    final host = at(tester, 0), right = at(tester, 1), partner = at(tester, 2), left = at(tester, 3);
    // The host at the lower edge, the partner across, the others at the sides
    // (the turn goes to the right, as at the table).
    expect(host.dy, greaterThan(partner.dy));
    expect(host.dx, partner.dx);
    expect(left.dx, lessThan(host.dx));
    expect(right.dx, greaterThan(host.dx));
    expect(left.dy, right.dy);
    expect((left.dy + right.dy) / 2, closeTo((host.dy + partner.dy) / 2, 1));
    expect(
      <SeatSide>[for (var i = 0; i < 4; i++) TableLayout.sideOf(i, 4)],
      <SeatSide>[SeatSide.bottom, SeatSide.right, SeatSide.top, SeatSide.left],
    );
    // Partners are one team.
    expect(find.descendant(of: find.byKey(const ValueKey<String>('seat-2')), matching: find.textContaining('Team 1')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey<String>('seat-3')), matching: find.textContaining('Team 2')), findsOneWidget);
    expect(find.text('Free seat'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a guest may take a free seat, not a taken one', (tester) async {
    int? sat;
    await show(tester, RoomSeatMap(info: room, mySeat: 1, onSit: (seat) => sat = seat));
    expect(find.text('Sit here'), findsOneWidget);
    await tester.tap(find.text('Sit here'));
    expect(sat, 2);
    sat = null;
    await tester.tap(find.text('Nikos'));
    expect(sat, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the host picks a player, who asks "Where to?", then any seat but their own', (tester) async {
    final taps = <int>[];
    await show(tester, RoomSeatMap(info: room, mySeat: 0, onTap: taps.add));
    await tester.tap(find.byKey(const ValueKey<String>('seat-2')), warnIfMissed: false);
    await tester.tap(find.text('Ali'), warnIfMissed: false);
    expect(taps, isEmpty, reason: 'nobody to move there, and the host stays');
    await tester.tap(find.text('Nikos'));
    expect(taps, <int>[3]);

    await show(tester, RoomSeatMap(info: room, mySeat: 0, picked: 3, onTap: taps.add));
    expect(find.text('Where to?'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>('seat-2')));
    expect(taps, <int>[3, 2]);
  });
}
