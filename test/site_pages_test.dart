import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastra/engine/cards.dart';
import 'package:pastra/engine/rules.dart';
import 'package:pastra/game/app_settings.dart';
import 'package:pastra/l10n/social_strings.dart';
import 'package:pastra/l10n/strings.dart';
import 'package:pastra/online/invite_link.dart';
import 'package:pastra/ui/fx/fx.dart';
import 'package:pastra/ui/page_words.dart';
import 'package:pastra/ui/screens/settings_screen.dart';
import 'package:pastra/ui/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The written pages next to the game (`web/*.html`): the rules and "about",
/// each in English and Greek.
const _twins = <(String, String)>[('rules.html', 'rules-el.html'), ('about.html', 'about-el.html')];

String _read(String file) => File('web/$file').readAsStringSync();

/// The numbers the rules pages may name, from the game itself.
Map<String, int> _numbers() {
  const pile = PastraRules.pileDefaults, sums = PastraRules.sumsDefaults;
  final ace = Cards.points(Cards.make(Cards.spades, Cards.ace));
  final jack = Cards.points(Cards.make(Cards.spades, Cards.jack));
  final ten = Cards.points(Cards.tenOfDiamonds);
  const most = PastraRules.mostCardsBonus;
  return <String, int>{
    'ace': ace,
    'jack': jack,
    'twoOfClubs': Cards.points(Cards.twoOfClubs),
    'tenOfDiamonds': ten,
    'mostCards': most,
    'round': <int>[for (var card = 0; card < 52; card++) Cards.points(card)].fold(most, (a, b) => a + b),
    'example': most + ten + 2 * ace + jack + pile.pastraPoints,
    for (final (name, rules) in <(String, PastraRules)>[('pile', pile), ('sums', sums)]) ...<String, int>{
      '$name.target': rules.targetScore,
      '$name.deal': rules.cardsPerDeal,
      '$name.pastra': rules.pastraPoints,
      '$name.jackOnJack': rules.jackOnJackPoints,
    },
  };
}

void main() {
  Fx.forceLow();
  const home = InviteLink.home;

  test('the rules and about pages come in English and Greek and name each other', () {
    for (final (en, el) in _twins) {
      for (final (file, lang) in <(String, String)>[(en, 'en'), (el, 'el')]) {
        final page = _read(file);
        expect(page, contains('<html lang="$lang">'), reason: file);
        expect(page, contains('<link rel="canonical" href="$home$file">'), reason: file);
        expect(page, contains('<link rel="alternate" hreflang="en" href="$home$en">'), reason: file);
        expect(page, contains('<link rel="alternate" hreflang="el" href="$home$el">'), reason: file);
        expect(RegExp('<h1>').allMatches(page), hasLength(1), reason: file);
        expect(RegExp('<meta name="description" content="[^"]{50,170}">').hasMatch(page), isTrue, reason: file);
      }
    }
  });

  test('the rules pages say the same numbers as the game', () {
    final numbers = _numbers();
    for (final file in <String>[_twins[0].$1, _twins[0].$2]) {
      final seen = <String>{};
      for (final m in RegExp('data-rule="([^"]+)">([^<]*)<').allMatches(_read(file))) {
        expect(m[2], '${numbers[m[1]]}', reason: '$file: ${m[1]}');
        seen.add(m[1]!);
      }
      expect(seen, numbers.keys.toSet(), reason: file);
    }
  });

  test('no written page has a dead link or promises a game without ads', () {
    final pages = <String>[for (final (en, el) in _twins) ...<String>[en, el], 'privacy.html', 'index.html'];
    for (final file in <String>[...pages, 'pages.css']) {
      final text = _read(file);
      for (final m in RegExp('(?:href|src)="([^"]*)"|url\\(\'([^\']*)\'\\)').allMatches(text)) {
        final link = m[1] ?? m[2]!;
        if (link.isEmpty || link.contains(':') || link.contains(r'$') || link.startsWith('flutter')) continue;
        final parts = link.split('#');
        final path = parts[0] == './' ? 'index.html' : parts[0];
        // Flutter puts the app's assets into assets/assets.
        final target = path.startsWith('assets/assets/') ? path.substring('assets/'.length) : 'web/$path';
        if (path.isNotEmpty) expect(File(target).existsSync(), isTrue, reason: '$file links to $link');
        if (parts.length > 1) {
          expect(path.isEmpty ? text : _read(path), contains('id="${parts[1]}"'), reason: '$file links to $link');
        }
      }
      expect(text.toLowerCase(), isNot(contains('no ads')), reason: file);
      expect(text, isNot(contains('χωρίς διαφημίσεις')), reason: file);
    }
  });

  test('search engines and browsers without JavaScript find the pages', () {
    final listed = RegExp('<loc>([^<]+)</loc>').allMatches(_read('sitemap.xml')).map((m) => m[1]).toList();
    expect(listed, <String>[
      home,
      for (final (en, el) in _twins) ...<String>['$home$en', '$home$el'],
      '${home}privacy.html',
    ]);
    expect(_read('robots.txt'), contains('Sitemap: ${home}sitemap.xml'));
  });

  group('the page of the game has words, not only a picture of the game', () {
    final page = _read('index.html');
    final intro = RegExp('<main id="intro"[^>]*>.*?</main>', dotAll: true).stringMatch(page) ?? '';
    final style = RegExp(r'#intro \{[^}]*\}').stringMatch(page) ?? '';

    test('in English to begin with, the same as the game says them', () {
      final words = pageWords('en');
      expect(RegExp('<h1').allMatches(page), hasLength(1));
      expect(intro, allOf(contains('>${words['title']}</h1>'), contains('>${words['text']}</p>')));
      for (final (file, name) in <(String, String)>[('rules.html', 'rules'), ('about.html', 'about'), ('privacy.html', 'privacy')]) {
        expect(intro, contains(RegExp('href="$file"[^>]*>${words[name]}</a>')));
      }
      // Nothing in another language beside them.
      expect(RegExp('<a ').allMatches(intro), hasLength(3));
    });

    test('in every language of the game', () {
      final seen = <String>{};
      for (final lang in AppSettings.languages) {
        final words = pageWords(lang);
        expect(words.keys, <String>['lang', 'title', 'text', 'rules', 'about', 'privacy']);
        expect(words['lang'], lang);
        expect(words['title'], allOf(contains('Πάστρα'), contains(Strings(lang).appSubtitle)));
        expect(words.values.every((w) => w.isNotEmpty), isTrue, reason: lang);
        seen.add(words['text']!);
      }
      expect(seen, hasLength(AppSettings.languages.length));
    });

    test('the game tells the page its language at the start and when it changes', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{'language': 'el'});
      final settings = await AppSettings.load();
      final told = <String?>[];
      keepPageWords(settings, tell: (json) => told.add((jsonDecode(json) as Map<String, dynamic>)['lang'] as String?));
      settings.language = 'de';
      settings.playerName = 'Eleni'; // something else changed
      expect(told, <String>['el', 'de']);
    });

    test('small, for everybody and never hidden from anybody', () {
      expect(intro, isNotEmpty);
      expect(intro, isNot(contains('hidden')));
      expect(style, isNot(matches(RegExp('display: none|visibility|opacity|clip|font-size: [0-9]px'))));
    });

    test('behind the game, where it takes no room, and the splash stays in the middle', () {
      expect(style, contains('position: fixed'));
      expect(page.indexOf('<main id="intro"'), inExclusiveRange(0, page.indexOf('<div id="app">')));
      expect(RegExp(r'#loading \{[^}]*\}').stringMatch(page), isNot(contains('padding')));
      // Out of the way of the Tab key once the game is there.
      expect(_read('flutter_bootstrap.js'), contains("querySelectorAll('#intro a')"));
    });
  });

  for (final (lang, file) in <(String, String)>[('en', 'about.html'), ('el', 'about-el.html'), ('tr', 'about.html')]) {
    testWidgets('settings > about opens the website in $lang (phone apps: copies its link)', (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{'language': lang});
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
      await tester.tap(find.text(Strings(lang).about));
      await tester.pumpAndSettle();
      final t = SocialStrings(lang);
      expect(find.text(t.website), findsOneWidget);
      await tester.tap(find.byTooltip(t.website));
      await tester.pump();
      expect(copied, '$home$file');
      await tester.pumpAndSettle();
    });
  }
}
