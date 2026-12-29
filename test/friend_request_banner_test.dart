import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastra/app.dart';
import 'package:pastra/game/app_settings.dart';
import 'package:pastra/online/social_service.dart';
import 'package:pastra/ui/screens/friends_screen.dart';
import 'package:pastra/ui/widgets/friend_request_banner.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/screens.dart';

/// Someone wants to be friends: the banner says so over every screen, but not
/// over an open window (it covered its title) nor over the friends screen
/// (the request is in its list), and on a phone it is as low as the app bar.
void main() {
  quietApp();

  Future<void> start(WidgetTester tester, Size size) async {
    await loadRealFonts();
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues(<String, Object>{'language': 'tr', 'sound': false, 'tutorialDone': true});
    final requests = SocialService.instance.requests;
    requests.value = const <PlayerStatus>[PlayerStatus(uid: 'n', name: 'Nikos', tag: '1221')];
    addTearDown(() => requests.value = const <PlayerStatus>[]);
    await tester.pumpWidget(PastraApp(settings: await AppSettings.load()));
    await tester.pumpAndSettle();
  }

  final banner = find.descendant(of: find.byType(FriendRequestBanner), matching: find.textContaining('Nikos', findRichText: true));

  testWidgets('waits while a window is open', (tester) async {
    await start(tester, const Size(874, 338));
    expect(banner, findsWidgets);
    final context = tester.element(find.byType(Scaffold).first);
    unawaited(showDialog<void>(context: context, builder: (_) => const Dialog(child: Text('window'))));
    await tester.pumpAndSettle();
    expect(find.text('window'), findsOneWidget);
    expect(banner, findsNothing);
    Navigator.of(context, rootNavigator: true).pop();
    await tester.pumpAndSettle();
    expect(banner, findsWidgets);
  });

  testWidgets('not over the friends screen', (tester) async {
    await start(tester, const Size(874, 338));
    final context = tester.element(find.byType(Scaffold).first);
    unawaited(Navigator.of(context).push(FriendsRoute()));
    await tester.pumpAndSettle();
    expect(find.byType(FriendsScreen), findsOneWidget);
    expect(banner, findsNothing);
  });

  testWidgets('is no lower than the app bar on a phone', (tester) async {
    await start(tester, const Size(874, 338));
    final box = tester.getRect(find.byKey(const ValueKey<String>('friend-request')));
    // (The app bar of a phone held sideways, see GameAppBar.height.)
    expect(box.bottom, lessThanOrEqualTo(46));
    expect(tester.takeException(), isNull);
  });
}
