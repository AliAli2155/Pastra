import 'dart:async';
import 'dart:math';

import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';

import '../game/app_settings.dart';
import '../game/friends.dart';
import '../game/name_filter.dart';
import '../l10n/strings.dart';
import '../notifications/notification_service.dart';
import 'claims.dart';
import 'online_service.dart';
import 'raw.dart';

/// A player found by their code, or a friend's live status.
class PlayerStatus {
  const PlayerStatus({
    required this.uid,
    required this.name,
    required this.tag,
    this.online = false,
    this.seen = 0,
    this.pic = '',
    this.frame = '',
    this.level = 0,
  });

  final String uid;
  final String name;
  final String tag;
  final bool online;

  /// Server time (ms) the player was last connected.
  final int seen;

  /// Avatar picture and frame names (empty when not published).
  final String pic;
  final String frame;

  /// Their level (0 when not published).
  final int level;
}

/// The player's own code ("Player #1270") and presence, and finding / watching
/// other players. Data: `users/<uid>` (name, tag, online, seen, frame, pic) and
/// `handles/<name~tag>` → uid (so that name + code finds the player).
class SocialService {
  SocialService._();

  static final SocialService instance = SocialService._();

  /// Off in widget tests (no Firebase there).
  static bool enabled = true;

  AppSettings? _settings;
  bool _starting = false;
  bool _started = false;
  StreamSubscription<DatabaseEvent>? _presence;
  StreamSubscription<DatabaseEvent>? _adds;
  StreamSubscription<DatabaseEvent>? _addsGone;

  /// Friend requests waiting for an answer (people who added this player).
  final ValueNotifier<List<PlayerStatus>> requests = ValueNotifier<List<PlayerStatus>>(const <PlayerStatus>[]);
  Timer? _debounce;
  String _syncedName = '';
  String _syncedFrame = '';
  String _syncedPic = '';
  int _syncedLevel = 0;
  final Random _rng = Random.secure();

  bool get started => _started;

  /// Gives the player a code (once) and keeps them shown as online while
  /// the app is open. Safe to call often.
  Future<void> start(AppSettings settings) async {
    if (!enabled || _started || _starting) return;
    _starting = true;
    try {
      if (await OnlineService.ensureReady() != null) return;
      _settings = settings;
      if (!await _sync()) return;
      final uid = OnlineService.uid;
      _presence = FirebaseDatabase.instance.ref('.info/connected').onValue.listen((e) async {
        if (e.snapshot.value != true) return;
        try {
          final me = OnlineService.ref('users/$uid');
          await me.child('online').onDisconnect().set(false);
          await me.child('seen').onDisconnect().set(ServerValue.timestamp);
          await me.update(<String, Object?>{'online': true, 'seen': ServerValue.timestamp});
        } catch (_) {}
      });
      settings.addListener(_onSettings);
      _listenAdds(settings);
      _started = true;
    } catch (_) {
    } finally {
      _starting = false;
    }
  }

  /// Somebody added this player by code: it shows up as a friend request
  /// (`friendAdds/<me>/<them>`) that the player accepts or declines.
  void _listenAdds(AppSettings s) {
    final me = OnlineService.uid;
    _adds = OnlineService.ref('friendAdds/$me').onChildAdded.listen((e) async {
      final from = e.snapshot.key;
      if (from == null || from == me) return;
      try {
        final st = await profile(from);
        if (st == null || st.name.isEmpty || s.friends.any((f) => f.uid == from && f.favorite)) {
          await OnlineService.ref('friendAdds/$me/$from').remove();
          return;
        }
        final isNew = requests.value.every((r) => r.uid != from);
        requests.value = withRequest(requests.value, st);
        if (isNew) {
          unawaited(NotificationService.instance.friendRequest(
            from: st.name,
            title: Strings(s.language).appTitle,
            body: PlayerHandle.format(st.name, st.tag),
          ));
        }
      } catch (_) {}
    });
    _addsGone = OnlineService.ref('friendAdds/$me').onChildRemoved.listen((e) {
      requests.value = withoutRequest(requests.value, e.snapshot.key);
    });
  }

  /// [list] with [r] added (once per player).
  @visibleForTesting
  static List<PlayerStatus> withRequest(List<PlayerStatus> list, PlayerStatus r) =>
      list.any((x) => x.uid == r.uid) ? list : <PlayerStatus>[...list, r];

  /// [list] without the request of [uid].
  @visibleForTesting
  static List<PlayerStatus> withoutRequest(List<PlayerStatus> list, String? uid) =>
      <PlayerStatus>[for (final r in list) if (r.uid != uid) r];

  /// Accepts a friend request: the player joins the friends list.
  Future<void> acceptRequest(AppSettings s, PlayerStatus r) async {
    s.addFriend(uid: r.uid, name: r.name, tag: r.tag);
    await _clearRequest(r.uid);
  }

  /// Declines a friend request.
  Future<void> declineRequest(PlayerStatus r) => _clearRequest(r.uid);

  Future<void> _clearRequest(String uid) async {
    requests.value = withoutRequest(requests.value, uid);
    try {
      await OnlineService.ref('friendAdds/${OnlineService.uid}/$uid').remove();
    } catch (_) {}
  }

  /// Tells [uid] that this player added them, so they get this player in
  /// their list as well.
  static Future<void> tellAdded(String uid) async {
    try {
      await OnlineService.ref('friendAdds/$uid/${OnlineService.uid}').set(<String, Object?>{'t': ServerValue.timestamp});
    } catch (_) {}
  }

  static String _nameOf(AppSettings s) {
    final name = s.handleName;
    return name.length > 16 ? name.substring(0, 16) : name;
  }

  /// Stops the presence and the name updates (e.g. when the player turns
  /// online features off); [start] begins again.
  void stop() {
    _presence?.cancel();
    _presence = null;
    _adds?.cancel();
    _adds = null;
    _addsGone?.cancel();
    _addsGone = null;
    requests.value = const <PlayerStatus>[];
    _debounce?.cancel();
    _settings?.removeListener(_onSettings);
    _started = false;
  }

  String _randomTag() => (1000 + _rng.nextInt(9000)).toString();

  /// Registers name + tag (a new tag when that pair is taken) and writes the
  /// public profile.
  Future<bool> _sync() async {
    final s = _settings;
    if (s == null) return false;
    final uid = OnlineService.uid;
    final name = _nameOf(s);
    var tag = s.playerTag ?? _randomTag();
    var key = PlayerHandle.keyOf(name, tag);
    if (key != s.handleKey) {
      var claimed = false;
      for (var attempt = 0; attempt < 12 && !claimed; attempt++) {
        await Claims.handle(key, current: s.handleKey);
        final tx = await OnlineService.ref('handles/$key').runTransaction((value) {
          if (value != null && value != uid) return Transaction.abort();
          return Transaction.success(uid);
        });
        if (tx.committed) {
          claimed = true;
        } else {
          tag = _randomTag();
          key = PlayerHandle.keyOf(name, tag);
        }
      }
      if (!claimed) return false;
      final old = s.handleKey;
      if (old != null && old != key) {
        unawaited(OnlineService.ref('handles/$old').remove().catchError((Object _) {}));
      }
      s.setHandle(tag: tag, key: key);
    }
    await OnlineService.ref('users/$uid').update(<String, Object?>{
      'name': name,
      'tag': tag,
      'frame': s.avatarFrame.name,
      'pic': s.avatarPic.name,
      'lvl': s.playerLevel,
    });
    _syncedName = name;
    _syncedFrame = s.avatarFrame.name;
    _syncedPic = s.avatarPic.name;
    _syncedLevel = s.playerLevel;
    return true;
  }

  /// A new name, avatar or level is published a moment after the last change.
  void _onSettings() {
    final s = _settings;
    if (s == null) return;
    if (_nameOf(s) == _syncedName &&
        s.avatarFrame.name == _syncedFrame &&
        s.avatarPic.name == _syncedPic &&
        s.playerLevel == _syncedLevel) {
      return;
    }
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 1500), () {
      _sync().catchError((Object _) => false);
    });
  }

  /// The player with this name and code; null when there is none.
  static Future<PlayerStatus?> find(String name, String tag) async {
    if (await OnlineService.ensureReady() != null) throw StateError('offline');
    final key = PlayerHandle.keyOf(name, tag);
    final h = await OnlineService.ref('handles/$key').once().timeout(const Duration(seconds: 8));
    final uid = h.snapshot.value;
    if (uid is! String) return null;
    final u = await OnlineService.ref('users/$uid').once().timeout(const Duration(seconds: 8));
    return _status(uid, u.snapshot.value);
  }

  /// The profile of [uid], somebody this player may not know (a friend
  /// request, an invitation): their name and code only when they are really
  /// theirs, see [confirmed].
  static Future<PlayerStatus?> profile(String uid) async {
    final u = await OnlineService.ref('users/$uid').once().timeout(const Duration(seconds: 8));
    final value = u.snapshot.value;
    final st = _status(uid, value);
    return st == null ? null : confirmed(st, await _ownerOf(_handleOf(value)));
  }

  /// The key of the name and code in the profile [v].
  static String _handleOf(Object? v) {
    final m = rawMap(v);
    return PlayerHandle.keyOf(rawText(m?['name']), rawText(m?['tag']));
  }

  static Future<Object?> _ownerOf(String key) async =>
      (await OnlineService.ref('handles/$key').once().timeout(const Duration(seconds: 8))).snapshot.value;

  /// Everybody writes their own profile, so anybody could call themselves
  /// "Ali #2155". Whose name and code it is stands in `handles` ([owner]);
  /// anybody else is just a "Player".
  @visibleForTesting
  static PlayerStatus confirmed(PlayerStatus s, Object? owner) => owner == s.uid
      ? s
      : PlayerStatus(
          uid: s.uid,
          name: neutralName,
          tag: '',
          online: s.online,
          seen: s.seen,
          pic: s.pic,
          frame: s.frame,
          level: s.level,
        );

  /// A friend's name, code and whether they are online, live.
  static Stream<PlayerStatus?> watch(String uid) async* {
    if (!enabled || await OnlineService.ensureReady() != null) return;
    String? checked;
    Object? owner;
    yield* OnlineService.ref('users/$uid').onValue.asyncMap((e) async {
      final st = _status(uid, e.snapshot.value);
      if (st == null) return null;
      // A new name: once, whose it is.
      final key = _handleOf(e.snapshot.value);
      if (key != checked) {
        owner = null;
        try {
          owner = await _ownerOf(key);
          checked = key;
        } catch (_) {}
      }
      return confirmed(st, owner);
    });
  }

  static PlayerStatus? _status(String uid, Object? v) {
    if (v is! Map) return null;
    return PlayerStatus(
      uid: uid,
      name: cleanName(v['name']),
      tag: '${v['tag'] ?? ''}',
      online: v['online'] == true,
      seen: rawInt(v['seen']),
      pic: rawText(v['pic']),
      frame: rawText(v['frame']),
      level: rawInt(v['lvl']),
    );
  }
}
