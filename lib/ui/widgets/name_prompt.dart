import 'package:flutter/material.dart';

import '../../game/app_settings.dart';
import '../../game/name_filter.dart';
import '../../l10n/social_strings.dart';
import 'text_prompt.dart';

/// Asks the player's name (first game, joining by link) and saves it.
/// Returns the name, or null when the player chose "later".
Future<String?> askPlayerName(BuildContext context) async {
  final settings = SettingsScope.read(context);
  final t = SocialStrings(settings.language);
  final name = await showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (_) => TextPrompt(
      icon: Icons.badge_rounded,
      title: t.yourName,
      hint: t.nameHint,
      note: t.nameWhy,
      maxLength: maxNameLength,
      cancel: t.later,
      confirm: t.save,
      text: settings.playerName,
      capitalization: TextCapitalization.words,
      check: (name) => nameAllowed(name) ? null : t.nameNotAllowed,
    ),
  );
  if (name == null || name.isEmpty) return null;
  settings.playerName = name.length > maxNameLength ? name.substring(0, maxNameLength) : name;
  return settings.playerName;
}
