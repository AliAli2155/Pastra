import 'dart:convert';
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

  test('the licences of the fonts go out with the game', () {
    // `licenses:` puts them into the NOTICES file of every build.
    final listed = RegExp(r'  licenses:\n((?:    - .*\n)+)').firstMatch(File('pubspec.yaml').readAsStringSync())?[1] ?? '';
    final texts = Directory('assets/fonts').listSync().map((f) => f.path).where((f) => f.endsWith('-OFL.txt')).toList();
    expect(texts, hasLength(2));
    for (final text in texts) {
      expect(listed, contains('- $text\n'));
    }
  });

  group('the privacy page tells what the GDPR asks for (article 13)', () {
    final page = File('web/privacy.html').readAsStringSync();
    String part(String lang) => RegExp('<section id="$lang".*?</section>', dotAll: true).stringMatch(page)!;
    const needed = <String, Map<String, String>>{
      'who is responsible': <String, String>{'en': 'Responsible for your data', 'el': 'Υπεύθυνος επεξεργασίας των δεδομένων σου'},
      'why, and on what legal basis': <String, String>{'en': 'Article 6(1)(b)', 'el': 'άρθρο 6 παρ. 1 στοιχ. β)'},
      'our legitimate interests': <String, String>{'en': 'Article 6(1)(f)', 'el': 'άρθρο 6 παρ. 1 στοιχ. στ)'},
      'how long': <String, String>{'en': 'How long it is kept', 'el': 'Πόσο καιρό μένουν'},
      'transfers abroad': <String, String>{'en': 'Data Privacy Framework', 'el': 'Data Privacy Framework'},
      'the right to object': <String, String>{'en': 'object to its use', 'el': 'να αντιταχθείς στη χρήση τους'},
      'where to complain': <String, String>{'en': 'https://www.dpa.gr/en', 'el': 'https://www.dpa.gr/el'},
      'whether it has to be given': <String, String>{'en': 'You do not have to give any of it', 'el': 'Δεν είσαι υποχρεωμένος/-η'},
      'a private address': <String, String>{'en': 'mailto:privacy@pastragame.com', 'el': 'mailto:privacy@pastragame.com'},
    };
    for (final MapEntry(key: what, value: texts) in needed.entries) {
      test(what, () {
        for (final MapEntry(key: lang, value: text) in texts.entries) {
          expect(part(lang), contains(text));
        }
      });
    }

    // What the game really does, found by comparing the page with the code.
    const practice = <String, Map<String, String>>{
      'recent players stay on the device': <String, String>{'en': 'up to 30 players', 'el': 'έως 30 παίκτες'},
      'presence in tournaments': <String, String>{'en': 'whether you are there', 'el': 'αν είσαι εκεί'},
      'the leaderboard row': <String, String>{'en': 'when it last changed', 'el': 'πότε άλλαξε τελευταία φορά'},
      'the version in crash reports': <String, String>{'en': 'the app version', 'el': 'την έκδοση της εφαρμογής'},
      'sharing an invitation': <String, String>{'en': 'WhatsApp or Telegram', 'el': 'WhatsApp ή Telegram'},
    };
    for (final MapEntry(key: what, value: texts) in practice.entries) {
      test(what, () {
        for (final MapEntry(key: lang, value: text) in texts.entries) {
          expect(part(lang), contains(text));
        }
      });
    }

    test('nothing new is stored online without a look at the page', () {
      final rules = jsonDecode(File('database.rules.json').readAsStringSync()) as Map<String, dynamic>;
      expect((rules['rules'] as Map<String, dynamic>).keys.toSet(), <String>{
        'rooms', 'claims', 'lobby', // tables and their codes
        'users', 'handles', // profile, player code, last time online
        'leaderboard', 'seasons', 'cups', 'invites', 'friendAdds',
      }, reason: 'new data online: say so in web/privacy.html (both languages), then add it here');
    });

    test('both languages say the same, and nothing is left to fill in', () {
      List<String?> tags(String lang) =>
          <String?>[for (final m in RegExp('<(h[1-3]|p|li|b|a)[ >]').allMatches(part(lang))) m[1]];
      expect(tags('en'), tags('el'));
      expect(page, isNot(matches(RegExp(r'\[[A-Z_]{4,}\]'))));
    });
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
