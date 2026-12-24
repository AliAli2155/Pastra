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
  test('the privacy page is next to the game', () {
    expect(InviteLink.privacy('tr'), 'https://aliali2155.github.io/Pastra/privacy.html#tr');
    final page = File('web/privacy.html').readAsStringSync();
    for (final lang in <String>['en', 'el', 'tr']) {
      expect(page, contains('<section id="$lang" lang="$lang">'));
    }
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
