import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastra/game/app_settings.dart';
import 'package:pastra/l10n/social_strings.dart';
import 'package:pastra/l10n/strings.dart';
import 'package:pastra/online/invite_link.dart';
import 'package:pastra/ui/fx/fx.dart';
import 'package:pastra/ui/screens/settings_screen.dart';
import 'package:pastra/ui/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Fx.forceLow();
  test('the privacy page is next to the game, in English and Greek', () {
    expect(InviteLink.privacy('el'), 'https://pastragame.com/privacy.html#el');
    final page = File('web/privacy.html').readAsStringSync();
    final parts = RegExp('<section id="([a-z]+)" lang="([a-z]+)">').allMatches(page);
    expect(<String>[for (final part in parts) '${part[1]} ${part[2]}'], <String>['en en', 'el el']);
    expect(RegExp('href="#([a-z]+)"').allMatches(page).map((link) => link[1]), <String>['en', 'el']);
  });

  test('the privacy page does not promise a game without ads', () {
    final page = File('web/privacy.html').readAsStringSync();
    for (final promise in <String>['no ads', 'used for advertising', 'Δεν έχει διαφημίσεις', 'για διαφήμιση']) {
      expect(page, isNot(contains(promise)));
    }
    expect(page, contains('Ads are planned'));
    expect(page, contains('Σχεδιάζουμε να προσθέσουμε διαφημίσεις'));
  });

  test('the privacy page names the company that hosts the site', () {
    final page = File('web/privacy.html').readAsStringSync();
    expect(page, contains('The website is hosted by Cloudflare'));
    expect(page, contains('Ο ιστότοπος φιλοξενείται στην Cloudflare'));
    expect(page, isNot(contains('GitHub Pages')));
  });

  testWidgets('settings > about opens the privacy page (phone apps: copies its link)', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{'language': 'en'});
    final settings = await AppSettings.load();
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map<Object?, Object?>)['text'] as String?;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await tester.pumpWidget(SettingsScope(
      settings: settings,
      child: MaterialApp(theme: buildPastraTheme(), home: const SettingsScreen()),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text(const Strings('en').about));
    await tester.pumpAndSettle();
    const t = SocialStrings('en');
    expect(find.text(t.privacy), findsOneWidget);
    await tester.tap(find.byTooltip(t.privacy));
    await tester.pump();
    expect(copied, InviteLink.privacy('en'));
    expect(find.text(t.linkCopied), findsOneWidget);
    await tester.pumpAndSettle();
  });
}
