import '../ui/share_stub.dart' if (dart.library.js_interop) '../ui/share_web.dart';

/// Invite links that open the game and join a room:
/// `https://pastragame.com/#/oda/1234`.
class InviteLink {
  InviteLink._();

  /// The published web version (used by the phone apps). Links to its old
  /// address, aliali2155.github.io/Pastra, are sent on by GitHub Pages.
  static const String home = 'https://pastragame.com/';

  /// The privacy page, next to the game (`web/privacy.html`), at the part in
  /// this language (it has English, Greek and Turkish; else it opens at the
  /// top, in English).
  static String privacy(String lang) => Uri.parse(pageAddress() ?? home).resolve('privacy.html#$lang').toString();

  static String forCode(String code) => '${pageAddress() ?? home}#/oda/$code';

  static String whatsapp(String text) => 'https://wa.me/?text=${Uri.encodeComponent(text)}';

  static String telegram(String url, String text) =>
      'https://t.me/share/url?url=${Uri.encodeComponent(url)}&text=${Uri.encodeComponent(text)}';

  /// The code of the link the web app was opened with (once).
  static String? takePending() => takeInviteCode();

  /// The room code in an address like `…#/oda/1234` (or `#/room/1234`).
  static String? codeIn(String address) {
    final m = RegExp(r'#/(?:oda|room)/(\d{4})/?$').firstMatch(address);
    return m?.group(1);
  }
}
