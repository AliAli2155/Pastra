import 'dart:convert';

import '../game/app_settings.dart';
import '../l10n/social_strings.dart';
import '../l10n/strings.dart';
import 'share_stub.dart' if (dart.library.js_interop) 'share_web.dart';

/// What Pastra is, in a few words and with the names of the written pages:
/// web/index.html shows it small under the splash and keeps it behind the
/// game, for search engines and screen readers, which cannot read a picture.
Map<String, String> pageWords(String lang) {
  final s = Strings(lang);
  final t = SocialStrings(lang);
  final name = s.appTitle.contains('Πάστρα') ? s.appTitle : '${s.appTitle} (Πάστρα)';
  return <String, String>{
    'lang': lang,
    'title': '$name – ${s.appSubtitle}',
    'text': t.pageText,
    'rules': s.rules,
    'about': s.about,
    'privacy': t.privacy,
  };
}

/// Web: gives the page its words in the language of the player, now and
/// whenever the language changes.
void keepPageWords(AppSettings settings, {void Function(String json) tell = tellPage}) {
  String? told;
  void look() {
    if (settings.language == told) return;
    tell(jsonEncode(pageWords(told = settings.language)));
  }

  settings.addListener(look);
  look();
}
