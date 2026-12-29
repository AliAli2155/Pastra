import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastra/engine/pastra_ai.dart';
import 'package:pastra/game/app_settings.dart';
import 'package:pastra/game/game_controller.dart';
import 'package:pastra/game/seasons.dart';
import 'package:pastra/game/seats.dart';
import 'package:pastra/ui/premium/premium.dart';
import 'package:pastra/ui/screens/game_screen.dart';
import 'package:pastra/ui/screens/progress_views.dart';
import 'package:pastra/ui/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/screens.dart';

/// The game's small windows on a phone held sideways, where the browser's
/// bar takes a part of the height: all of it can be seen, nothing is cut.
void main() {
  quietApp();
  const sizes = <Size>[Size(844, 337), Size(667, 300), Size(390, 700), Size(1280, 720)];

  Future<AppSettings> settingsIn(String language) {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'language': language,
      'sound': false,
      'haptics': false,
      'tutorialDone': true,
      'turnSeconds': 0,
    });
    return AppSettings.load();
  }

  List<String> problems(WidgetTester tester, Size size) {
    final out = <String>[];
    final error = tester.takeException();
    if (error != null) out.add('$error'.split('\n').first);
    final screen = Offset.zero & size;
    final texts = find.descendant(of: find.byType(Dialog), matching: find.byType(RichText)).evaluate();
    if (texts.isEmpty) out.add('no window');
    for (final e in texts) {
      final p = e.renderObject! as RenderParagraph;
      final seen = MatrixUtils.transformRect(p.getTransformTo(null), Offset.zero & p.size);
      if (p.didExceedMaxLines) out.add('cut: ${p.text.toPlainText()}');
      if (!screen.contains(seen.topLeft) || !screen.contains(seen.bottomRight)) out.add('outside: ${p.text.toPlainText()}');
    }
    return out;
  }

  for (final size in sizes) {
    testWidgets('the end of a season at ${size.width.toInt()}x${size.height.toInt()}', (tester) async {
      await loadRealFonts();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      final bad = <String>[];
      for (final language in AppSettings.languages) {
        await tester.pumpWidget(SettingsScope(
          settings: await settingsIn(language),
          child: MaterialApp(
            theme: buildPastraTheme(),
            locale: Locale(language),
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showSeasonResult(
                    context,
                    const SeasonBadge(season: '202612', rank: 7, tier: SeasonTier.top10),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ));
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        bad.addAll(problems(tester, size).map((p) => '$language: $p'));
        await tester.pumpWidget(const SizedBox());
      }
      expect(bad, isEmpty, reason: bad.take(6).join('\n'));
    });

    testWidgets('leaving a game at ${size.width.toInt()}x${size.height.toInt()}', (tester) async {
      await loadRealFonts();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      final bad = <String>[];
      for (final language in AppSettings.languages) {
        final settings = await settingsIn(language);
        final c = GameController.cupLocal(settings, seats: SeatInfo.lineup(2, AiLevel.easy), rules: settings.rules);
        await tester.pumpWidget(SettingsScope(
          settings: settings,
          child: MaterialApp(theme: buildPastraTheme(), locale: Locale(language), home: GameScreen(controller: c)),
        ));
        await tester.pump(const Duration(milliseconds: 500));
        tester.takeException();
        await tester.tap(find.byType(GlassIconButton).first);
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump(const Duration(milliseconds: 400));
        bad.addAll(problems(tester, size).map((p) => '$language: $p'));
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 6));
        tester.takeException();
      }
      expect(bad, isEmpty, reason: bad.take(6).join('\n'));
    });
  }
}
