import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pastra/online/invite_link.dart';

/// The game's own address is written in the app (links the phone apps share)
/// and in the page head (link previews, search engines): always the same one.
void main() {
  test('the phone apps share links to the site', () {
    expect(InviteLink.home, 'https://pastragame.com/');
    expect(InviteLink.forCode('1234'), 'https://pastragame.com/#/room/1234');
  });

  test('the page head names the same address', () {
    final page = File('web/index.html').readAsStringSync();
    const home = InviteLink.home;
    expect(page, contains('<link rel="canonical" href="$home">'));
    expect(page, contains('<meta property="og:url" content="$home">'));
    expect(page, contains('<meta property="og:image" content="${home}og-image.jpg">'));
    expect(page, contains('"url": "$home"'));
    expect(page, contains('"image": "${home}og-image.jpg"'));
    expect(page, isNot(contains('github.io')));
  });

  test('the host serves the site at the same address', () {
    final settings = File('tool/cloudflare/wrangler.jsonc').readAsStringSync();
    final host = Uri.parse(InviteLink.home).host;
    expect(settings, contains('{ "pattern": "$host/*", "zone_name": "$host" }'));
  });
}
