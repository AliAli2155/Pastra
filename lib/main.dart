import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app.dart';
import 'build_info.dart';
import 'game/app_settings.dart';
import 'game/crash_reports.dart';
import 'game/freeze_log.dart';
import 'game/game_controller.dart';
import 'game/progression.dart';
import 'game/sound.dart';
import 'online/leaderboard.dart';
import 'ui/ege/table_stage.dart';
import 'ui/fx/fx.dart';
import 'ui/page_words.dart';
import 'ui/theme.dart';
import 'ui/widgets/pastra_title.dart';
import 'ui/widgets/playing_card.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Android and iOS: crash reports (never holds up the start for long).
  await startCrashReports().timeout(const Duration(seconds: 4), onTimeout: () {});
  if (!kIsWeb) {
    // Played sideways, like other card game apps, full screen.
    await SystemChrome.setPreferredOrientations(<DeviceOrientation>[
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }
  final settings = await AppSettings.load();
  // The pictures of the court cards that have one (before the first card).
  await CourtImages.load();
  unawaited(PastraConfetti.load());
  // Load the sounds in the background so the first ones are not late.
  unawaited(SoundFx.instance.preload());
  GameController.onGameFinished = (s) {
    FreezeLog.note('leaderboard update');
    unawaited(Leaderboard.submit(s));
  };
  // Automatic graphics quality: switches decoration off on slow devices.
  Fx.watch();
  // Preview builds: freezes are recorded (Settings > About).
  if (BuildInfo.preview) unawaited(FreezeLog.start());
  if (kIsWeb) keepPageWords(settings);
  runApp(PastraApp(settings: settings));
  // Safari (and every other browser without the WebAssembly build): what a
  // game needs is made while the lobby stands still.
  if (kIsWeb && !kIsWasm) unawaited(_prepareGame(settings));
}

Future<void> _prepareGame(AppSettings settings) async {
  await TableCloth.rehearse(settings.tableTheme, WidgetsBinding.instance.platformDispatcher.views.first);
  await CardArt.prepare(backs: <CardBackStyle>{settings.cardBack, ...Progression.backLevel.keys});
}
