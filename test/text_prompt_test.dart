import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastra/game/app_settings.dart';
import 'package:pastra/l10n/social_strings.dart';
import 'package:pastra/ui/premium/premium.dart';
import 'package:pastra/ui/screens/friends_screen.dart';
import 'package:pastra/ui/theme.dart';
import 'package:pastra/ui/widgets/name_prompt.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/screens.dart';

/// The small windows that ask for a line of text (a friend's code, my name):
/// on a phone held sideways the browser's bar and the keyboard leave little
/// room, and still nothing may be squeezed.
void main() {
  quietApp();

  /// What is left of the screen, and the height of the keyboard over it.
  const views = <(String, Size, double)>[
    ("Safari's bar, as on Ali's phone", Size(844, 337), 0),
    ('full screen', Size(844, 390), 0),
    ('a small phone with the bar', Size(667, 300), 0),
    ('upright', Size(390, 700), 0),
    ('a computer', Size(1280, 720), 0),
    ("Safari's bar and the keyboard", Size(844, 337), 190),
    ('a small phone, the bar and the keyboard', Size(667, 300), 160),
    ('upright with the keyboard', Size(390, 700), 330),
  ];

  Future<void> open(WidgetTester tester, String prompt, String language, Size size, double keyboard) async {
    SharedPreferences.setMockInitialValues(<String, Object>{'language': language, 'sound': false, 'haptics': false});
    final settings = await AppSettings.load();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(SettingsScope(
      settings: settings,
      child: MaterialApp(
        theme: buildPastraTheme(),
        locale: Locale(language),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => prompt == 'friend' ? askFriendCode(context) : askPlayerName(context),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  /// Everything wrong with the open window.
  List<String> problems(WidgetTester tester, Size size, double keyboard) {
    final out = <String>[];
    final error = tester.takeException();
    if (error != null) out.add('$error'.split('\n').first);
    final window = tester.getRect(find.descendant(of: find.byType(Dialog), matching: find.byType(Material)).first);
    if ((window.center.dx - size.width / 2).abs() > 1) out.add('not in the middle: $window');
    if (window.top < 0 || window.bottom > size.height - keyboard) out.add('not all of it can be seen: $window');
    // The words in the field lie inside its frame, with some air around them.
    final field = tester.getRect(find.byType(InputDecorator));
    final words = tester.getRect(find.byType(EditableText));
    if (field.height < 40) out.add('the field is ${field.height.round()} high');
    if (words.top - field.top < 4 || field.bottom - words.bottom < 4) out.add('words $words outside the field $field');
    for (final e in find.descendant(of: find.byType(Dialog), matching: find.byType(RichText)).evaluate()) {
      final p = e.renderObject! as RenderParagraph;
      if (p.didExceedMaxLines || p.size.width + 0.5 < p.getMinIntrinsicWidth(double.infinity)) out.add('cut: ${p.text.toPlainText()}');
      if (!window.inflate(0.5).contains(tester.getRect(find.byWidget(e.widget)).center)) out.add('outside: ${p.text.toPlainText()}');
    }
    return out;
  }

  for (final prompt in <String>['friend', 'name']) {
    for (final (what, size, keyboard) in views) {
      testWidgets('$prompt: $what', (tester) async {
        await loadRealFonts();
        final bad = <String>[];
        for (final language in AppSettings.languages) {
          await open(tester, prompt, language, size, keyboard);
          bad.addAll(problems(tester, size, keyboard).map((p) => '$language: $p'));
          await tester.pumpWidget(const SizedBox());
        }
        expect(bad, isEmpty, reason: bad.take(6).join('\n'));
      });
    }
  }

  testWidgets('the two buttons are the same size and the text stays when the keyboard comes', (tester) async {
    await loadRealFonts();
    await open(tester, 'friend', 'tr', const Size(844, 337), 0);
    const t = SocialStrings('tr');
    expect(tester.widget<GoldButton>(find.byType(GoldButton)).label, t.add);
    expect(tester.getSize(find.byType(GoldButton)), tester.getSize(find.byType(GlassButton)));
    await tester.enterText(find.byType(TextField), 'Eleni #1234');
    tester.view.viewInsets = const FakeViewPadding(bottom: 190);
    await tester.pumpAndSettle();
    expect(find.text('Eleni #1234'), findsOneWidget);
    expect(tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus, isTrue);
    expect(problems(tester, const Size(844, 337), 190), isEmpty);
  });
}
