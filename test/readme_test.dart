import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The README people see on GitHub, in English and in Greek.
const _readmes = <String>['README.md', 'README.el.md'];

String _read(String file) => File(file).readAsStringSync();

/// The commands of a README, without the comments behind them.
List<String> _commands(String text) => <String>[
      for (final block in RegExp(r'```\w*\n(.*?)```', dotAll: true).allMatches(text))
        for (final line in block[1]!.split('\n'))
          if (line.split('#').first.trim().startsWith(RegExp(r'flutter |dart |firebase ')))
            line.split('#').first.trim(),
    ];

void main() {
  test('the README is in English and Greek, and each links to the other', () {
    expect(_read('README.md'), contains('[Ελληνικά](README.el.md)'));
    expect(_read('README.el.md'), contains('[English](README.md)'));
  });

  test('both READMEs have the same sections and commands', () {
    List<int> headings(String file) => <int>[
          for (final m in RegExp(r'^(#+) ', multiLine: true).allMatches(_read(file).replaceAll(RegExp(r'```.*?```', dotAll: true), '')))
            m[1]!.length,
        ];
    expect(headings('README.el.md'), headings('README.md'));
    expect(headings('README.md').length, greaterThan(8));
    expect(_commands(_read('README.el.md')), _commands(_read('README.md')));
  });

  test('the files the README names exist', () {
    for (final file in _readmes) {
      final text = _read(file);
      final named = <String>{
        for (final m in RegExp(r'\]\((?!https?:|#)([^)#]+)').allMatches(text)) m[1]!,
        for (final m in RegExp(r'`((?:lib|tool|test|web|docs|\.github)/[\w./-]*)`').allMatches(text)) m[1]!,
      };
      expect(named, isNotEmpty, reason: file);
      for (final path in named) {
        expect(FileSystemEntity.typeSync(path), isNot(FileSystemEntityType.notFound), reason: '$file: $path');
      }
    }
  });

  test('the README does not tell people to overwrite the hand-written texts', () {
    for (final file in _readmes) {
      expect(_read(file), isNot(contains('gen.py')), reason: file);
    }
  });
}
