import 'package:flutter_test/flutter_test.dart';
import 'package:pastra/game/app_settings.dart';
import 'package:pastra/game/friends.dart';
import 'package:pastra/online/invites.dart';
import 'package:pastra/online/social_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

PlayerStatus _p(String uid, [String name = 'Ali']) => PlayerStatus(uid: uid, name: name, tag: '2155');

void main() {
  group('friend requests', () {
    test('a request is listed once per player', () {
      var list = const <PlayerStatus>[];
      list = SocialService.withRequest(list, _p('a'));
      list = SocialService.withRequest(list, _p('b', 'Bea'));
      list = SocialService.withRequest(list, _p('a'));
      expect(list.map((r) => r.uid).toList(), <String>['a', 'b']);
    });

    test('answering removes only that request', () {
      final list = <PlayerStatus>[_p('a'), _p('b', 'Bea')];
      expect(SocialService.withoutRequest(list, 'a').map((r) => r.uid), <String>['b']);
      expect(SocialService.withoutRequest(list, 'zzz'), hasLength(2));
      expect(SocialService.withoutRequest(list, null), hasLength(2));
    });

    test('a request does not add a friend until it is accepted', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final settings = await AppSettings.load();
      expect(settings.friends, isEmpty);
      final r = _p('a');
      settings.addFriend(uid: r.uid, name: r.name, tag: r.tag);
      expect(settings.friends.single.uid, 'a');
      expect(settings.friends.single.favorite, isTrue);
      // Accepting twice keeps a single entry.
      settings.addFriend(uid: r.uid, name: 'Ali B', tag: r.tag);
      expect(settings.friends, hasLength(1));
      expect(settings.friends.single.name, 'Ali B');
    });
  });

  test('a name and code only count when they belong to that player', () {
    // `handles/ali~2155` says whose they are.
    expect(SocialService.confirmed(_p('a'), 'a').name, 'Ali');
    for (final owner in <Object?>['b', null, 5]) {
      final fake = SocialService.confirmed(_p('a'), owner);
      expect(fake.uid, 'a');
      expect(fake.name, 'Player');
      expect(fake.tag, '');
    }
  });

  test('an invitation shows the name I know a friend by, else the confirmed one', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final settings = await AppSettings.load();
    settings.addFriend(uid: 'a', name: 'Maria', tag: '1111');
    expect(Invites.senderName('a', const <String, Friend>{}, _p('a')), 'Ali #2155');
    expect(Invites.senderName('a', <String, Friend>{for (final f in settings.friends) f.uid: f}, _p('a', 'Ali')), 'Maria #1111');
    expect(Invites.senderName('b', const <String, Friend>{}, null), 'Player');
  });

  test('a friend who takes a name that is not theirs keeps the one I know', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final settings = await AppSettings.load();
    settings.addFriend(uid: 'a', name: 'Maria', tag: '1111');
    void heard(PlayerStatus s) =>
        settings.updateFriendInfo(s.uid, name: s.name, tag: s.tag, pic: s.pic, frame: s.frame);
    heard(SocialService.confirmed(_p('a', 'Nikos'), 'somebody else'));
    expect(settings.friends.single.name, 'Maria');
    expect(settings.friends.single.tag, '1111');
    heard(SocialService.confirmed(_p('a', 'Nikos'), 'a'));
    expect(settings.friends.single.name, 'Nikos');
  });
}
