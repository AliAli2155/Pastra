import 'package:flutter_test/flutter_test.dart';
import 'package:pastra/engine/rules.dart';
import 'package:pastra/game/app_settings.dart';
import 'package:pastra/l10n/online_strings.dart';
import 'package:pastra/l10n/strings.dart';
import 'package:pastra/l10n/translations.dart';

void main() {
  test('every language has every text, with the same placeholders', () {
    final english = kTranslations['en']!;
    final placeholder = RegExp(r'\{(\w+)\}');
    Set<String> names(String s) => placeholder.allMatches(s).map((m) => m.group(1)!).toSet();
    for (final code in AppSettings.languages) {
      final table = kTranslations[code];
      expect(table, isNotNull, reason: code);
      expect(table!.keys.toSet(), english.keys.toSet(), reason: code);
      for (final key in english.keys) {
        expect(names(table[key]!), names(english[key]!), reason: '$code.$key');
      }
      expect(kLanguageNames[code], isNotNull);
      expect(kBotNames[code], hasLength(40), reason: code);
      expect(kBotNames[code]!.toSet(), hasLength(40), reason: '$code: duplicate bot names');
      for (final v in GameVariant.values) {
        expect(Strings(code).rulesSections(v), hasLength(8), reason: '$code ${v.name}');
      }
    }
  });

  test('the rules say that four of a kind voids only the first deal of a round', () {
    const firstDeal = <String, String>{
      'el': 'στο πρώτο μοίρασμα του γύρου',
      'en': 'in the first deal of a round',
      'tr': 'Turun ilk dağıtımında',
      'de': 'beim ersten Austeilen der Runde',
      'fr': 'à la première donne de la manche',
      'es': 'en el primer reparto de la ronda',
      'it': 'alla prima distribuzione della mano',
      'pt': 'na primeira distribuição da rodada',
      'ru': 'при первой раздаче раунда',
      'bg': 'при първото раздаване на рунда',
      'ar': 'في أول توزيع من الجولة',
      'zh': '每轮第一次发牌时',
    };
    for (final code in AppSettings.languages) {
      for (final v in GameVariant.values) {
        final dealing = Strings(code).rulesSections(v)[1].last;
        expect(dealing, contains(firstDeal[code]!), reason: '$code ${v.name}');
      }
    }
  });

  test('placeholders are filled in', () {
    expect(Strings('en').stats(3, 5), 'Won 3 of 5');
    expect(Strings('tr').takes(4), '4 kart alırsın');
    expect(Strings('de').round(2), 'Runde 2');
  });

  test('online texts exist in every language with the same placeholders', () {
    final en = OnlineStrings.keysOf('en');
    expect(en, isNotEmpty);
    for (final lang in AppSettings.languages) {
      expect(OnlineStrings.keysOf(lang), en, reason: lang);
    }
  });
}
