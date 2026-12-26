import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pastra/game/app_settings.dart';
import 'package:pastra/l10n/translations.dart';

/// Turkish is a language of the game, not of the repository: the code, the
/// notes, the scripts and the pages are in English (the README and the pages
/// also in Greek).
final _turkish = RegExp(r'[ğĞşŞıİ]|kapak|\bokey\b|pi[sş]ti|πιστί', caseSensitive: false);

/// Common Turkish words written without Turkish letters (batch files).
final _turkishAscii = RegExp(
  r'\b(icin|ve|bir|ile|olarak|calistir|calisiyor|hazir|degil|dosya|telefon|yayinla|yayin|kurulum|kazanma|bulunamadi)\b',
  caseSensitive: false,
);

/// Files that need Turkish to do their work.
const _allowed = <String>{
  'lib/game/name_filter.dart', // rude words in Turkish too
  'test/name_filter_test.dart',
  'test/l10n_test.dart', // checks the Turkish texts
  'test/english_only_test.dart',
};

/// The first word of the old invite links, which must keep working.
const _oldLinks = <String>{'lib/online/invite_link.dart', 'web/index.html', 'test/social_test.dart'};

Iterable<File> _files(String dir, String extensions, {bool recursive = true}) => Directory(dir)
    .listSync(recursive: recursive)
    .whereType<File>()
    .where((f) => RegExp('\\.($extensions)\$').hasMatch(f.path));

String _name(File f) => f.path.replaceAll(r'\', '/').replaceFirst(RegExp(r'^\./'), '');

void main() {
  final code = <File>[
    for (final f in <File>[
      ..._files('lib', 'dart'),
      ..._files('test', 'dart'),
      ..._files('tool', 'dart|py|mjs|yml'),
      ..._files('web', 'html|js|css'),
    ])
      // The texts of the game, Turkish among them.
      if (!_name(f).startsWith('lib/l10n/') && !_name(f).startsWith('tool/l10n/')) f,
  ];
  final notes = <File>[..._files('docs', 'md'), ..._files('.', 'bat|sh', recursive: false), File('README.md'), File('README.el.md')];

  Set<String?> found(RegExp words, File f) => words.allMatches(f.readAsStringSync()).map((m) => m[0]).toSet();

  test('no Turkish in the code, the notes, the scripts and the pages', () {
    expect(code.length, greaterThan(100));
    expect(notes.length, greaterThan(8));
    final bad = <String, Set<String?>>{
      for (final f in <File>[...code, ...notes])
        if (!_allowed.contains(_name(f)) && found(_turkish, f).isNotEmpty) _name(f): found(_turkish, f),
      for (final f in notes)
        if (found(_turkishAscii, f).isNotEmpty) '${_name(f)} ': found(_turkishAscii, f),
    };
    expect(bad, isEmpty);
  });

  test('no Turkish file names', () {
    final names = <String>[for (final f in <File>[...code, ...notes]) _name(f)];
    final words = RegExp('kapak|telefon|yayinla|arastirma|bildirim|kurulum|kazanma', caseSensitive: false);
    expect(names.where(words.hasMatch), isEmpty);
  });

  test('only the readers of old invite links know the word "oda"', () {
    final names = <String>{
      for (final f in <File>[...code, ...notes])
        if (_name(f) != 'test/english_only_test.dart' && found(RegExp(r'\boda\b'), f).isNotEmpty) _name(f),
    };
    expect(names, _oldLinks);
  });

  test('the texts of the other languages have no Turkish card words', () {
    for (final f in _files('lib/l10n', 'dart')) {
      expect(found(RegExp('kapakAlti'), f), isEmpty, reason: _name(f));
    }
    for (final lang in AppSettings.languages.where((l) => l != 'tr')) {
      final texts = <String>[
        ...kTranslations[lang]!.values,
        for (final game in kRules[lang]!.values)
          for (final section in game) ...section,
      ];
      expect(texts.where(_turkish.hasMatch), isEmpty, reason: lang);
    }
  });
}
