import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Google AdSense knows the site by one publisher number, in the page heads
/// and in `ads.txt`.
const _publisher = 'pub-5206291492275788';
const _pages = <String>['index.html', 'rules.html', 'rules-el.html', 'about.html', 'about-el.html'];

String _read(String file) => File('web/$file').readAsStringSync();

void main() {
  for (final file in _pages) {
    test('$file names the AdSense account in its head', () {
      final head = _read(file).split('</head>').first;
      expect(head, contains('<meta name="google-adsense-account" content="ca-$_publisher">'));
    });
  }

  test('ads.txt lets Google, and nobody else, sell ads for the site', () {
    final lines = _read('ads.txt').split('\n').where((line) => line.trim().isNotEmpty);
    expect(lines, <String>['google.com, $_publisher, DIRECT, f08c47fec0942fa0']);
  });

  for (final file in _pages.skip(1)) {
    test('$file has one place for an ad, between two parts of the text', () {
      final page = _read(file);
      final name = file.split(RegExp('[-.]')).first;
      expect(RegExp('data-ad="').allMatches(page), hasLength(1));
      expect(page, matches(RegExp('</(p|ul|table)>\\s*<div class="ad" data-ad="$name"></div>\\s*<h2')));
      expect(page.split('</head>').first, contains('<script src="ads.js" defer></script>'));
    });
  }

  test('an empty place takes no room on the page', () {
    expect(_read('pages.css'), contains('.ad:empty { display: none; }'));
  });

  test('no page loads ads while the privacy page says they are off', () {
    if (!_read('privacy.html').contains('not switched on yet')) return;
    for (final file in <String>[..._pages, 'privacy.html']) {
      expect(_read(file), isNot(contains('googlesyndication')), reason: file);
    }
    expect(_read('ads.js'), contains('var on = false;'));
  });
}
