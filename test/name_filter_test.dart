import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastra/game/app_settings.dart';
import 'package:pastra/game/name_filter.dart';
import 'package:pastra/l10n/social_strings.dart';
import 'package:pastra/online/cup_service.dart';
import 'package:pastra/online/leaderboard.dart';
import 'package:pastra/online/lobby.dart';
import 'package:pastra/online/room_session.dart';
import 'package:pastra/ui/fx/fx.dart';
import 'package:pastra/ui/screens/settings_screen.dart';
import 'package:pastra/ui/theme.dart';
import 'package:pastra/ui/widgets/name_prompt.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<AppSettings> _settings([Map<String, Object> saved = const <String, Object>{}]) async {
  SharedPreferences.setMockInitialValues(<String, Object>{'language': 'en', ...saved});
  return AppSettings.load();
}

void main() {
  Fx.forceLow();
  group('nameAllowed', () {
    // Real names and words that contain, or look like, a swear word.
    for (final name in <String>[
      '', 'Ali', 'Ali55', 'Eleni', 'Şık Ali', 'Elif Uçkan', 'Cassandra', 'Hancock', 'Harshit', 'Yoshito', //
      'Nazim', 'Nigeria', 'Siriporn', 'Scunthorpe', 'Götz', 'Pic', 'Therapist', 'Malakasa', 'Kike', 'Got it', //
      'Πέτρος', 'Σάββας', 'Μαλακάσα', 'Мария', 'Людмила', 'Psychiko', 'محمد', '小明', 'J.R.', 'A B C', '🔥🔥',
    ]) {
      test('allows "$name"', () => expect(nameAllowed(name), isTrue));
    }

    for (final name in <String>[
      'fuck', 'FUCK you', 'fuuuuck', 'f u c k', 'f.u.c.k', 'fu\u200Bck', 'Sh1t', 'b1tch', 'A55hole', 'motherfucker', //
      'nigger', 'n1gg3r', 'Hitler', 'orospu', '0r0spu', 'Orospu Çocuğu', 'siktir', 'SİKTİR', 'piç', 'göt', 'amk', 'amk31', //
      'μαλάκας', 'ΜΑΛΑΚΑΣ', 'malakas', 'πουτάνα', 'γαμώτο', 'сука', 'хуй', 'пиздец', 'педераст', 'Arschloch', //
      'Hurensohn', 'connard', 'enculé', 'gilipollas', 'hijo de puta', 'vaffanculo', 'stronzo', 'caralho', 'شرموطة', '傻逼',
    ]) {
      test('refuses "$name"', () => expect(nameAllowed(name), isFalse));
    }
  });

  test('cleanName trims, and shows a refused name as "Player"', () {
    expect(cleanName('  Ali '), 'Ali');
    expect(cleanName('fuck'), 'Player');
    // No name stays no name (bots; the screens have their own word for it).
    expect(cleanName(''), '');
    expect(cleanName(null), '');
    expect(cleanName(42), '');
  });

  group('my own name', () {
    test('a refused name is not kept', () async {
      final settings = await _settings();
      settings.playerName = 'Ali';
      settings.playerName = 'orospu';
      expect(settings.playerName, '');
      expect(settings.handleName, 'Player');
    });

    test('one saved by an older version is dropped at the start', () async {
      expect((await _settings(<String, Object>{'playerName': 'siktir'})).playerName, '');
      expect((await _settings(<String, Object>{'playerName': 'Eleni'})).playerName, 'Eleni');
    });
  });

  group('names of other players are hidden', () {
    test('in a room', () {
      final info = roomInfoFrom(
        <String, Object?>{'players': 2},
        <String, Object?>{
          's0': <String, Object?>{'uid': 'a', 'name': 'Eleni'},
          's1': <String, Object?>{'uid': 'b', 'name': 'fuck'},
        },
      );
      expect(info.seats.map((s) => s.name), <String>['Eleni', 'Player']);
    });

    test('on the leaderboard', () {
      final rows = LeaderEntry.parseAll(<String, Object?>{
        'a': <String, Object?>{'name': 'fuck', 'xp': 10},
      });
      expect(rows.single.name, 'Player');
    });

    test('on the open tables', () {
      final tables = OpenTable.parseAll(<String, Object?>{
        '1234': <String, Object?>{'host': 'a', 'name': 'fuck', 'players': 2, 'joined': 1, 'created': 1000},
      }, now: 1000);
      expect(tables.single.name, 'Player');
    });

    test('in a cup', () {
      final cup = CupData.parse('c1', <String, Object?>{
        'players': <String, Object?>{
          'a': <String, Object?>{'name': 'fuck', 't': 1},
        },
      });
      expect(cup.signups.single.name, 'Player');
    });
  });

  testWidgets('settings: a refused name shows why', (tester) async {
    final settings = await _settings();
    await tester.pumpWidget(SettingsScope(
      settings: settings,
      child: MaterialApp(theme: buildPastraTheme(), home: const SettingsScreen()),
    ));
    await tester.pumpAndSettle();
    final message = const SocialStrings('en').nameNotAllowed;
    await tester.enterText(find.byType(TextField).first, 'Ali');
    await tester.pump();
    expect(find.text(message), findsNothing);
    await tester.enterText(find.byType(TextField).first, 'fuck');
    await tester.pump();
    expect(find.text(message), findsOneWidget);
    expect(settings.playerName, '');
  });

  testWidgets('name prompt: a refused name keeps the question open', (tester) async {
    final settings = await _settings();
    await tester.pumpWidget(SettingsScope(
      settings: settings,
      child: MaterialApp(
        theme: buildPastraTheme(),
        home: Builder(builder: (context) => TextButton(onPressed: () => askPlayerName(context), child: const Text('ask'))),
      ),
    ));
    await tester.tap(find.text('ask'));
    await tester.pumpAndSettle();
    const t = SocialStrings('en');
    await tester.enterText(find.byType(TextField), 'fuck');
    await tester.tap(find.text(t.save));
    await tester.pumpAndSettle();
    expect(find.text(t.nameNotAllowed), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Eleni');
    await tester.tap(find.text(t.save));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(settings.playerName, 'Eleni');
  });
}
