import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastra/game/app_settings.dart';
import 'package:pastra/l10n/online_strings.dart';
import 'package:pastra/online/room_session.dart';
import 'package:pastra/ui/screens/cup_hub_screen.dart';
import 'package:pastra/ui/screens/friends_screen.dart';
import 'package:pastra/ui/screens/online_screen.dart';
import 'package:pastra/ui/theme.dart';
import 'package:pastra/ui/widgets/game_header.dart';
import 'package:pastra/ui/widgets/menu_tiles.dart';
import 'package:pastra/ui/widgets/quick_chat.dart';
import 'package:pastra/ui/widgets/rules_editor.dart';

import 'support/screens.dart';

/// An iPhone held sideways in Safari, as measured there: the browser's bar
/// leaves 338 of the height, the notch takes 62 on both sides and the home
/// bar 20 at the bottom. In every language:
///  * no text is squeezed (cut off at its lower edge), too small to read, in
///    the wrong font, under the notch or below the screen;
///  * nothing scrolls by just a few pixels (it should have fitted).
/// With Safari's row of tabs only 285 is left: there the letters may get
/// smaller, but still nothing is cut off.
void main() {
  quietApp();
  const notch = FakeViewPadding(left: 62, right: 62, bottom: 20);

  /// The smallest letters, in real pixels.
  const smallest = 7.9;

  final screens = <SweepScreen>[
    ...sweepScreens,
    SweepScreen('friends', (_) => const FriendsScreen()),
    SweepScreen('cup_hub', (_) => const CupHubScreen(name: 'Konstantina')),
    SweepScreen('waiting_room_2', (_) => const _WaitingRoom(players: 2)),
    SweepScreen('waiting_room_4', (_) => const _WaitingRoom(players: 4)),
    SweepScreen('rules_dialog', (_) => const _WaitingRoom(players: 2), setUp: (t) => _open(t, showRulesDialog)),
    SweepScreen('chat', (_) => const _WaitingRoom(players: 2), setUp: (t) => _open(t, (c) => showQuickChat(c, (_) {}))),
    SweepScreen('invite', (_) => const _WaitingRoom(players: 2), setUp: (t) => _open(t, _invite)),
  ];

  List<String> wrong(WidgetTester tester, Size size) {
    final lowest = size.height < 300;
    final out = <String>{};
    for (final e in find.byType(RichText).evaluate()) {
      final p = e.renderObject! as RenderParagraph;
      final text = p.text.toPlainText().trim();
      if (text.isEmpty || !p.attached || !p.hasSize || p.size.isEmpty) continue;
      final style = p.text.style;
      if ((style?.fontFamily ?? '').contains('Icons')) continue;
      if (p.size.height + 0.6 < p.getMaxIntrinsicHeight(p.size.width)) out.add('squeezed: $text');
      final toScreen = p.getTransformTo(null);
      final seen = MatrixUtils.transformRect(toScreen, Offset.zero & p.size);
      final scroll = Scrollable.maybeOf(e)?.position.axis;
      if (scroll != Axis.horizontal && (seen.left < 61 || seen.right > size.width - 61)) out.add('under the notch: $text');
      if (scroll != Axis.vertical && seen.bottom > size.height) out.add('below the screen: $text');
      final letters = p.textScaler.scale(style?.fontSize ?? 14) * toScreen.entry(0, 0).abs();
      // (A card on the table may be turned: only upright text is measured.)
      if (!lowest && toScreen.entry(0, 1).abs() < 0.01 && letters < smallest) out.add('only ${letters.toStringAsFixed(1)} high: $text');
      if (style?.fontFamily != null && !<String>[appFont, 'Manrope'].contains(style!.fontFamily)) {
        out.add('in ${style.fontFamily}: $text');
      }
      if (style?.fontFamily == null) out.add('without a font: $text');
    }
    for (final s in tester.stateList<ScrollableState>(find.byType(Scrollable))) {
      final more = s.position.maxScrollExtent;
      if (!lowest && s.position.axis == Axis.vertical && more > 0.5 && more < 40) out.add('scrolls by only ${more.toStringAsFixed(0)}');
    }
    return out.toList();
  }

  for (final (size, language) in <(Size, String)>[
    for (final height in <double>[338, 285])
      for (final language in AppSettings.languages) (Size(874, height), language),
  ]) {
    testWidgets('${size.height.toInt()} high in $language', (tester) async {
      await loadRealFonts();
      final bad = <String>[];
      for (final screen in screens) {
        tester.view.padding = notch;
        tester.view.viewPadding = notch;
        await pumpSweepScreen(tester, screen, size, language);
        final error = tester.takeException();
        if (error != null) bad.add('${screen.name}: ${'$error'.split('\n').first}');
        bad.addAll(wrong(tester, size).map((w) => '${screen.name}: $w'));
        await leaveSweepScreen(tester);
        tester.takeException();
      }
      expect(bad, isEmpty, reason: bad.join('\n'));
    }, timeout: const Timeout(Duration(minutes: 2)));
  }
}

Future<void> _open(WidgetTester tester, Future<void> Function(BuildContext context) show) async {
  unawaited(show(tester.element(find.byType(LobbyLayout))));
  await tester.pumpAndSettle();
}

Future<void> _invite(BuildContext context) {
  final settings = SettingsScope.read(context);
  for (final (i, name) in <String>['Eleni', 'Nikos', 'Παναγιώτης'].indexed) {
    settings.addFriend(uid: 'friend$i', name: name, tag: '120$i');
  }
  return showInviteFriendsSheet(context, '2280');
}

/// The waiting room as its host sees it.
class _WaitingRoom extends StatelessWidget {
  const _WaitingRoom({required this.players});

  final int players;

  @override
  Widget build(BuildContext context) {
    final t = OnlineStrings(SettingsScope.of(context).language);
    final info = RoomInfo(
      exists: true,
      hostUid: 'me',
      players: players,
      seats: <RoomSeat>[
        const RoomSeat(uid: 'me', name: 'Konstantinos', online: true, pic: 'diamond', frame: 'silver'),
        const RoomSeat(uid: 'a', name: 'Παναγιώτης123456', online: true, pic: 'boat'),
        for (var i = 2; i < players; i++) const RoomSeat(),
      ],
    );
    return Scaffold(
      appBar: GameAppBar(icon: Icons.public, title: Text(t.online)),
      body: Felt(
        child: SafeArea(
          top: false,
          child: LobbyLayout(
            codeCard: RoomCodeCard(code: '3920', onInviteFriends: () {}),
            table: players == 4 ? RoomSeatMap(info: info, mySeat: 0, onTap: (_) {}) : RoomTable(info: info),
            seats: <Widget>[
              if (players == 2)
                for (var i = 0; i < 2; i++) RoomSeatRow(info: info, index: i, mine: i == 0),
            ],
            actions: <Widget>[
              if (players == 4) SeatArrangeControls(seatChoice: true, onSeatChoice: (_) {}),
              Text(t.botFills, textAlign: TextAlign.center),
              const SizedBox(height: 10),
              BigButton(icon: Icons.play_arrow_rounded, label: t.start, onPressed: () {}),
            ],
          ),
        ),
      ),
    );
  }
}
