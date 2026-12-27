import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';

import '../engine/cards.dart';
import '../engine/game_state.dart';
import '../engine/pastra_ai.dart';
import '../engine/pastra_engine.dart';
import '../engine/perspective.dart';
import '../engine/rules.dart';
import '../game/app_settings.dart';
import '../game/economy.dart';
import '../game/game_controller.dart';
import '../game/name_filter.dart';
import '../game/online_link.dart';
import '../game/seats.dart';
import 'claims.dart';
import 'lobby.dart';
import 'online_service.dart';
import 'raw.dart';
import 'room_social.dart';

/// One seat of a room as stored in the database.
class RoomSeat {
  final String? uid;
  final String name;
  final bool bot;
  final bool online;

  /// Bot seats: index of the bot's name (the same on every screen), -1 = unknown.
  final int botIndex;

  /// The player's avatar picture and frame names (empty when unknown).
  final String pic;
  final String frame;

  /// Their card back (`CardBackStyle` name).
  final String back;

  const RoomSeat({
    this.uid,
    this.name = '',
    this.bot = false,
    this.online = false,
    this.botIndex = -1,
    this.pic = '',
    this.frame = '',
    this.back = '',
  });

  bool get taken => uid != null || bot;
}

/// The player's avatar picture, frame and card back, written into their
/// seat so that the others see them at the table.
Map<String, Object?> _avatar(AppSettings settings) =>
    <String, Object?>{'pic': settings.avatarPic.name, 'frame': settings.avatarFrame.name, 'back': settings.cardBack.name};

/// Room data everybody may read: settings and who sits where.
class RoomInfo {
  final bool exists;
  final String hostUid;
  final int players;
  final String status; // lobby | playing | closed
  final bool hostOnline;
  final AiLevel level;
  final int turnSeconds;
  final List<RoomSeat> seats;

  /// Seats (host numbering) whose player is gone and played by a bot.
  final List<int> standIns;

  /// Guests may pick their own free seat in the waiting room (the host can
  /// turn it off and seat everybody).
  final bool seatChoice;

  const RoomInfo({
    this.exists = false,
    this.hostUid = '',
    this.players = 2,
    this.status = 'lobby',
    this.hostOnline = true,
    this.level = AiLevel.medium,
    this.turnSeconds = 0,
    this.seats = const <RoomSeat>[],
    this.standIns = const <int>[],
    this.seatChoice = true,
  });

  int get joined => seats.where((s) => s.uid != null).length;
}

/// Watches `meta` and `seats` of a room and exposes them as [info].
class RoomWatcher extends ChangeNotifier {
  RoomWatcher(this.code) {
    _meta = OnlineService.ref('rooms/$code/meta').onValue.listen((e) {
      _metaValue = rawMap(e.snapshot.value);
      _rebuild();
    });
    _seats = OnlineService.ref('rooms/$code/seats').onValue.listen((e) {
      _seatsValue = rawMap(e.snapshot.value);
      _rebuild();
    });
  }

  final String code;
  RoomInfo info = const RoomInfo();

  /// What is stored for seat [i] (to move it to another seat as it is).
  Map<String, dynamic>? seatData(int i) => rawMap(_seatsValue?['s$i']);
  StreamSubscription<DatabaseEvent>? _meta;
  StreamSubscription<DatabaseEvent>? _seats;
  Map<String, dynamic>? _metaValue;
  Map<String, dynamic>? _seatsValue;
  bool _disposed = false;

  void _rebuild() {
    info = roomInfoFrom(_metaValue, _seatsValue);
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _meta?.cancel();
    _seats?.cancel();
    super.dispose();
  }
}

// ======================================================================
// Host
// ======================================================================

/// The player who created the room. Runs the game: the engine lives in the
/// host's [GameController], guests only send their moves and receive the
/// state they are allowed to see.
class HostRoom implements OnlineLink {
  HostRoom._(
    this.code,
    this.players,
    this.level,
    this.settings,
    this.watcher,
    this._presence, {
    this.isPublic = false,
    this.autoStart = false,
    this.stake = 0,
  }) : social = RoomSocial(code: code, mySeat: 0, players: players) {
    if (isPublic) watcher.addListener(_syncLobby);
  }

  @override
  final RoomSocial social;

  /// Entry fee of the table (its salon), paid by everybody when the game
  /// starts.
  @override
  final int stake;

  /// Listed in the lobby (open tables), so anybody can join.
  final bool isPublic;

  /// Starts by itself as soon as every seat is taken (quick match).
  final bool autoStart;

  /// Rules for this room instead of the host's settings (tournament matches
  /// are played to a fixed target).
  PastraRules? rulesOverride;

  /// Tournament match: the bot (name index) for each seat that no person
  /// takes, their level, how many people are expected and when to start
  /// anyway (with bots for whoever did not come).
  Map<int, int> seatBots = const <int, int>{};
  AiLevel? botLevel;
  int? expectedPeople;
  DateTime? startBy;
  int _listedJoined = 1;

  /// The lobby entry (public tables) and the subscription that keeps it
  /// there across reconnects.
  Map<String, Object?> _lobbyEntry = const <String, Object?>{};
  StreamSubscription<void>? _lobbySub;

  /// Moves the player on seat [from] to seat [to] (a free seat), or swaps
  /// the two players – only in the waiting room. The host's own seat (0)
  /// stays where it is: everybody else is seated around it.
  Future<void> moveSeat(int from, int to) async {
    if (from == to || from <= 0 || to <= 0 || from >= players || to >= players) return;
    if (watcher.info.status != 'lobby') return;
    final update = seatMoveUpdate(watcher.seatData(from), watcher.seatData(to), from, to);
    if (update.isEmpty) return;
    await OnlineService.ref('rooms/$code/seats').update(update).catchError((Object _) {});
  }

  /// Lets the guests pick their own free seat, or seats them only by the
  /// host's hand.
  void setSeatChoice(bool allowed) {
    OnlineService.ref('rooms/$code/meta/seatChoice').set(allowed).catchError((Object _) {});
  }

  void _listInLobby(Map<String, Object?> entry) {
    _lobbyEntry = entry;
    _lobbySub = Lobby.keepListed(code, () => <String, Object?>{..._lobbyEntry, 'joined': _listedJoined});
  }

  void _unlist() {
    _lobbySub?.cancel();
    _lobbySub = null;
    Lobby.remove(code);
  }

  @override
  final String code;
  @override
  final int players;
  final AiLevel level;
  final AppSettings settings;
  final RoomWatcher watcher;
  final StreamSubscription<void> _presence;

  GameController? controller;
  final List<StreamSubscription<DatabaseEvent>> _moveSubs = <StreamSubscription<DatabaseEvent>>[];
  final Map<int, int> _lastMove = <int, int>{};
  int _published = -1;
  Future<void> _writes = Future<void>.value();
  bool _closed = false;

  /// Opens the room with a fixed [code] (a tournament match): both players
  /// know the code, the host creates it and the guest joins. Taking it over
  /// again after a reconnect is allowed for the same host. The code ends with
  /// the host's uid, so nobody else can open the room before them, and only
  /// the players of the match ([seatsFor], uid by seat) can sit down in it.
  static Future<HostRoom> createWithCode(
    AppSettings settings, {
    required String code,
    required String name,
    required PastraRules rules,
    int players = 2,
    Map<int, int> seatBots = const <int, int>{},
    AiLevel botLevel = AiLevel.medium,
    int? expectedPeople,
    DateTime? startBy,
    Map<int, String> seatsFor = const <int, String>{},
  }) async {
    final uid = OnlineService.uid;
    await Claims.room(code);
    final tx = await OnlineService.ref('rooms/$code/meta').runTransaction((value) {
      if (value is Map && value['host'] != uid) return Transaction.abort();
      return Transaction.success(<String, Object?>{
        'host': uid,
        'players': players,
        'status': 'lobby',
        'hostOnline': true,
        'level': botLevel.name,
        'turn': settings.turnSeconds,
        if (seatsFor.isNotEmpty) 'seatsFor': <String, String>{for (final s in seatsFor.entries) 's${s.key}': s.value},
        'created': OnlineService.serverNow,
      });
    });
    if (!tx.committed) throw const OnlineException('started');
    await OnlineService.ref('rooms/$code/seats/s0').set(<String, Object?>{
      'uid': uid,
      'name': name,
      'online': true,
      ..._avatar(settings),
    });
    final presence = OnlineService.keepOnline(<String>[
      'rooms/$code/meta/hostOnline',
      'rooms/$code/seats/s0/online',
    ]).listen((_) {}, onError: (Object _) {});
    return HostRoom._(code, players, botLevel, settings, RoomWatcher(code), presence, autoStart: true)
      ..rulesOverride = rules
      ..seatBots = seatBots
      ..botLevel = botLevel
      ..expectedPeople = expectedPeople
      ..startBy = startBy;
  }

  static Future<HostRoom> create(
    AppSettings settings, {
    required int players,
    required AiLevel level,
    required String name,
    bool public = false,
    bool autoStart = false,
    int stake = 0,
  }) async {
    if (stake > settings.chips) throw const OnlineException('chips');
    final rnd = Random.secure();
    for (var attempt = 0; attempt < 10; attempt++) {
      final code = (1000 + rnd.nextInt(9000)).toString();
      final uid = OnlineService.uid;
      Object? taken;
      await Claims.room(code);
      Future<TransactionResult> claim() => OnlineService.ref('rooms/$code/meta').runTransaction((value) {
        taken = value;
        if (value != null) return Transaction.abort();
        return Transaction.success(<String, Object?>{
          'host': uid,
          'players': players,
          'status': 'lobby',
          'hostOnline': true,
          'level': level.name,
          'turn': settings.turnSeconds,
          'stake': stake,
          'created': OnlineService.serverNow,
        });
      });
      var tx = await claim();
      // The code of a room nobody cleared away (its host vanished): free it.
      if (!tx.committed && roomIsStale(taken, OnlineService.serverNow)) {
        try {
          await OnlineService.ref('rooms/$code').remove();
          tx = await claim();
        } catch (_) {
          // Somebody else was faster: another code.
        }
      }
      if (!tx.committed) continue;
      await OnlineService.ref('rooms/$code/seats/s0').set(<String, Object?>{
        'uid': uid,
        'name': name,
        'online': true,
        ..._avatar(settings),
      });
      final presence = OnlineService.keepOnline(<String>[
        'rooms/$code/meta/hostOnline',
        'rooms/$code/seats/s0/online',
      ]).listen((_) {}, onError: (Object _) {});
      final room = HostRoom._(
        code,
        players,
        level,
        settings,
        RoomWatcher(code),
        presence,
        isPublic: public,
        autoStart: autoStart,
        stake: stake,
      );
      if (public) {
        room._listInLobby(<String, Object?>{
          'host': uid,
          'name': name,
          'players': players,
          'joined': 1,
          'level': level.name,
          'stake': stake,
          'created': OnlineService.serverNow,
        });
      }
      return room;
    }
    throw const OnlineException('network');
  }

  /// Keeps the number of players in the lobby list up to date.
  void _syncLobby() {
    if (_closed || _started) return;
    final joined = watcher.info.joined;
    if (joined < 1 || joined == _listedJoined) return;
    _listedJoined = joined;
    Lobby.setJoined(code, joined);
  }

  bool _started = false;

  /// Fills the empty seats with bots and starts the game.
  Future<GameController> start() async {
    final info = watcher.info;
    _started = true;
    if (isPublic) _unlist();
    final seats = <SeatInfo>[const SeatInfo.human()];
    final botNames = SeatInfo.randomBotNames(players);
    for (var i = 1; i < players; i++) {
      final rs = i < info.seats.length ? info.seats[i] : const RoomSeat();
      if (rs.uid != null) {
        seats.add(SeatInfo.remote(rs.name, pic: rs.pic, frame: rs.frame, back: rs.back));
      } else {
        // At a table with an entry fee the bots play their best (nobody
        // collects the pot by beating easy bots).
        final botLevel = this.botLevel ??
            (stake > 0 ? AiLevel.hard : ((i == 2 && !level.atLeast(AiLevel.medium)) ? AiLevel.medium : level));
        final botIndex = seatBots[i] ?? botNames[i];
        seats.add(SeatInfo.bot(botLevel, botIndex));
        await OnlineService.ref('rooms/$code/seats/s$i').set(<String, Object?>{
          'bot': true,
          'name': '',
          'online': true,
          'botIndex': botIndex,
        });
      }
    }
    final state = PastraEngine.newGame(rules: rulesOverride ?? settings.rules, numPlayers: players);
    final c = GameController(settings: settings, seats: seats, state: state, link: this);
    controller = c;
    for (var i = 1; i < players; i++) {
      if (!seats[i].isRemote) continue;
      final seat = i;
      _moveSubs.add(
        OnlineService.ref('rooms/$code/moves/s$seat').onValue.listen((e) {
          final message = readSeatMessage(e.snapshot.value, _lastMove[seat] ?? 0);
          if (message == null) return;
          _lastMove[seat] = message.n;
          final card = message.card;
          final ready = message.ready;
          if (card != null) c.submitRemoteMove(seat, card);
          if (ready != null) c.remoteReady(seat, ready);
        }),
      );
    }
    c.addListener(_onChange);
    _publish();
    await OnlineService.ref('rooms/$code/meta/status').set('playing');
    return c;
  }

  void _onChange() {
    final c = controller;
    if (c == null || _closed) return;
    if (c.stateVersion != _published) _publish();
  }

  void _publish() {
    final c = controller;
    if (c == null) return;
    _published = c.stateVersion;
    for (final view in hostViews(c, _published).entries) {
      final seat = view.key;
      _writes = _writes.then((_) => OnlineService.ref('rooms/$code/views/s$seat').set(view.value)).catchError((Object _) {});
    }
  }

  @override
  void sendMove(int card) {}

  @override
  void sendReady(int round) {}

  @override
  void reportStandIns(Set<int> seats) {
    final ref = OnlineService.ref('rooms/$code/meta/bots');
    (seats.isEmpty ? ref.remove() : ref.set((seats.toList()..sort()))).catchError((Object _) {});
  }

  @override
  bool isRemoteOnline(int seat) {
    final seats = watcher.info.seats;
    return seat < seats.length ? seats[seat].online : false;
  }

  @override
  void close() {
    if (_closed) return;
    _closed = true;
    if (isPublic) {
      watcher.removeListener(_syncLobby);
      // A started game was unlisted already (removing the entry again is
      // refused by the database rules: it no longer exists).
      if (!_started) _unlist();
    }
    controller?.removeListener(_onChange);
    for (final s in _moveSubs) {
      s.cancel();
    }
    _presence.cancel();
    social.dispose();
    // Tells the guests that the room is over.
    OnlineService.ref('rooms/$code/meta/status').set('closed').catchError((Object _) {});
    OnlineService.ref('rooms/$code/meta/hostOnline').set(false).catchError((Object _) {});
    // Then the room goes, so its code is free again. Not after a rematch
    // offer: guests may still have to read where the new table is, and that
    // room is cleared by whoever needs its code later ([roomIsStale]).
    if (social.nextCode == null) OnlineService.ref('rooms/$code').remove().catchError((Object _) {});
    watcher.dispose();
  }
}

// ======================================================================
// Guest
// ======================================================================

class GuestRoom implements OnlineLink {
  GuestRoom._(this.code, this._mySeat, this.settings, this.watcher, this._presence, {this.stake = 0, int players = 2})
      : social = RoomSocial(code: code, mySeat: _mySeat, players: players) {
    _viewSub = OnlineService.ref('rooms/$code/views/s$_mySeat').onValue.listen(_onView, onError: (Object _) {});
    watcher.addListener(_onRoom);
  }

  @override
  final String code;

  /// The player's seat. In the waiting room it can change: the player picks
  /// a free seat ([sitAt]) or the host moves them ([HostRoom.moveSeat]).
  int get mySeat => _mySeat;
  int _mySeat;

  @override
  final RoomSocial social;
  final AppSettings settings;
  final RoomWatcher watcher;
  StreamSubscription<void> _presence;

  /// Entry fee of the table (from the room), paid when the game starts.
  @override
  final int stake;

  /// Set when the first state of the game arrives.
  final ValueNotifier<GameController?> controller = ValueNotifier<GameController?>(null);

  /// True when the host closed the room (or stayed offline for a while).
  final ValueNotifier<bool> closed = ValueNotifier<bool>(false);

  StreamSubscription<DatabaseEvent>? _viewSub;
  Timer? _hostGoneTimer;
  int _lastView = -1;
  int _moveCounter = 0;
  bool _left = false;

  @override
  int get players => watcher.info.exists ? watcher.info.players : social.players;

  /// The room of the player's online game if it is still going on and their
  /// seat is still theirs (a bot is playing it meanwhile); otherwise null.
  static Future<String?> stillSeated(AppSettings settings) async {
    final code = settings.lastRoom;
    if (code == null) return null;
    try {
      final meta = rawMap((await OnlineService.ref('rooms/$code/meta').once().timeout(const Duration(seconds: 8))).snapshot.value);
      final seats = rawMap((await OnlineService.ref('rooms/$code/seats').once().timeout(const Duration(seconds: 8))).snapshot.value);
      final uid = OnlineService.uid;
      final mine = seats != null && seats.values.any((s) => rawMap(s)?['uid'] == uid);
      if (meta != null && meta['status'] == 'playing' && meta['hostOnline'] != false && mine) return code;
      settings.rememberRoom(null);
    } catch (_) {}
    return null;
  }

  /// Joins the room; [seat] takes exactly that seat (tournament matches).
  static Future<GuestRoom> join(String code, AppSettings settings, String name, {int? seat}) async {
    final uid = OnlineService.uid;
    final DataSnapshot metaSnap;
    final DataSnapshot seatsSnap;
    try {
      // `once()` instead of `get()`: on the web `get()` can fail just after
      // connecting.
      metaSnap = (await OnlineService.ref('rooms/$code/meta').once().timeout(const Duration(seconds: 8))).snapshot;
      seatsSnap = (await OnlineService.ref('rooms/$code/seats').once().timeout(const Duration(seconds: 8))).snapshot;
    } catch (_) {
      throw const OnlineException('network');
    }
    final meta = rawMap(metaSnap.value);
    if (meta == null || meta['status'] == 'closed') throw const OnlineException('notFound');
    final players = rawInt(meta['players'], 2) == 4 ? 4 : 2;
    final stake = rawInt(meta['stake']);
    final seats = rawMap(seatsSnap.value);
    int? mine;
    for (var i = 0; i < players; i++) {
      if (rawMap(seats?['s$i'])?['uid'] == uid) mine = i;
    }
    if (mine == null) {
      if (meta['status'] != 'lobby') throw const OnlineException('started');
      if (stake > 0) {
        final salon = Economy.salonFor(stake);
        if (settings.playerLevel < salon.minLevel) throw const OnlineException('level');
        if (settings.chips < stake) throw const OnlineException('chips');
      }
      for (var i = seat ?? 1; i < (seat == null ? players : seat + 1) && mine == null; i++) {
        final tx = await OnlineService.ref('rooms/$code/seats/s$i').runTransaction((value) {
          if (value != null) return Transaction.abort();
          return Transaction.success(<String, Object?>{'uid': uid, 'name': name, 'online': true, ..._avatar(settings)});
        });
        if (tx.committed) mine = i;
      }
      if (mine == null) throw const OnlineException('full');
    }
    final presence = OnlineService.keepOnline(<String>['rooms/$code/seats/s$mine/online']).listen((_) {}, onError: (Object _) {});
    return GuestRoom._(code, mine, settings, RoomWatcher(code), presence, stake: stake, players: players);
  }

  void _onRoom() {
    final info = watcher.info;
    final gone = !info.exists || info.status == 'closed';
    if (gone) {
      _hostClosed();
      return;
    }
    // Moved to another seat (by the host, or by ourselves): follow it.
    if (info.status == 'lobby') {
      final now = followSeat(info.seats, OnlineService.uid, _mySeat);
      if (now != _mySeat) _seatMoved(now);
    }
    if (!info.hostOnline) {
      _hostGoneTimer ??= Timer(const Duration(seconds: 20), _hostClosed);
    } else {
      _hostGoneTimer?.cancel();
      _hostGoneTimer = null;
    }
    _showStandIns();
  }

  /// Takes the free seat [seat] in the waiting room (when the host allows
  /// it) and gives the old one back, both at once: nobody may sit on two
  /// seats. The database refuses a seat somebody else has just taken.
  Future<bool> sitAt(int seat) async {
    final info = watcher.info;
    if (_left || info.status != 'lobby' || !info.seatChoice) return false;
    if (seat <= 0 || seat >= info.players || seat == _mySeat) return false;
    final uid = OnlineService.uid;
    final mine = watcher.seatData(_mySeat) ?? <String, dynamic>{};
    try {
      if (watcher.seatData(seat) != null) return false;
      await OnlineService.ref('rooms/$code/seats').update(
            seatMoveUpdate(<String, dynamic>{...mine, 'uid': uid, 'online': true}, null, _mySeat, seat),
          );
      if (seat != _mySeat) _seatMoved(seat);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Our seat is now [seat]: presence, the view of the game and the chat
  /// go with it.
  void _seatMoved(int seat) {
    final old = _mySeat;
    _mySeat = seat;
    social.mySeat = seat;
    _presence.cancel();
    OnlineService.ref('rooms/$code/seats/s$old/online').onDisconnect().cancel().catchError((Object _) {});
    _presence = OnlineService.keepOnline(<String>['rooms/$code/seats/s$seat/online']).listen((_) {}, onError: (Object _) {});
    _viewSub?.cancel();
    _viewSub = OnlineService.ref('rooms/$code/views/s$seat').onValue.listen(_onView, onError: (Object _) {});
  }

  /// The seats the host's bots play for, in our numbering.
  void _showStandIns() {
    final info = watcher.info;
    controller.value?.setStandIns(<int>[for (final real in info.standIns) rotateSeat(real, mySeat, info.players)]);
  }

  void _hostClosed() {
    if (_left) return;
    closed.value = true;
    controller.value?.markOnlineClosed();
  }

  void _onView(DatabaseEvent event) {
    if (_left) return;
    final view = readHostView(event.snapshot.value, _lastView);
    if (view == null) return;
    _lastView = view.version;
    var c = controller.value;
    if (c == null) {
      c = _buildController(view.state);
      controller.value = c;
      _showStandIns();
    }
    c.applyHostView(view.state, translateHostEvent(view.events, mySeat, watcher.info.players));
  }

  GameController _buildController(GameState state) {
    final info = watcher.info;
    // Leaving now and coming back later takes the seat back from the bot.
    settings.rememberRoom(code);
    return GameController(
      settings: settings,
      seats: guestSeats(info, mySeat, state.numPlayers),
      state: state,
      link: this,
      isGuest: true,
      hostTurnSeconds: info.turnSeconds,
    );
  }

  @override
  void sendMove(int card) => _sendToHost(<String, Object?>{'card': card});

  /// Ready for the next round: through the same slot as the moves (only the
  /// host reads it), the host shows everybody who is ready.
  @override
  void sendReady(int round) => _sendToHost(<String, Object?>{'ready': round});

  void _sendToHost(Map<String, Object?> message) {
    // Always increasing, also after reconnecting with a fresh GuestRoom.
    _moveCounter = max(_moveCounter + 1, DateTime.now().microsecondsSinceEpoch);
    OnlineService.ref('rooms/$code/moves/s$mySeat')
        .set(<String, Object?>{'n': _moveCounter, ...message})
        .catchError((Object _) {});
  }

  @override
  bool isRemoteOnline(int seat) => true;

  @override
  void reportStandIns(Set<int> seats) {}

  /// Leaves the room (from the lobby the seat is given back).
  @override
  void close() {
    if (_left) return;
    _left = true;
    _hostGoneTimer?.cancel();
    _viewSub?.cancel();
    watcher.removeListener(_onRoom);
    _presence.cancel();
    social.dispose();
    final seatRef = OnlineService.ref('rooms/$code/seats/s$mySeat');
    if (watcher.info.status == 'lobby') {
      seatRef.remove().catchError((Object _) {});
    } else {
      seatRef.child('online').set(false).catchError((Object _) {});
    }
    watcher.dispose();
  }
}

/// Whether a room (its `meta`) was left behind and may be cleared away by
/// anybody: opened more than a day ago. The database allows it after 24
/// hours; the extra hour is for clocks that are a little off.
bool roomIsStale(Object? meta, int now) {
  final created = rawMap(meta)?['created'];
  return created is num && now - created > const Duration(hours: 25).inMilliseconds;
}

/// Where the local player sits now: [current] while it is still theirs,
/// otherwise the seat with their uid (the host moved them), or [current]
/// when they are nowhere (on their way, or gone).
int followSeat(List<RoomSeat> seats, String? uid, int current) {
  if (uid == null) return current;
  if (current < seats.length && seats[current].uid == uid) return current;
  for (var i = 0; i < seats.length; i++) {
    if (seats[i].uid == uid) return i;
  }
  return current;
}

/// The database update that moves what is on seat [from] to seat [to] and,
/// when [to] is taken, what is there to [from] (a swap); empty when there is
/// nothing to move.
Map<String, Object?> seatMoveUpdate(Map<String, dynamic>? fromData, Map<String, dynamic>? toData, int from, int to) {
  if (fromData == null && toData == null) return const <String, Object?>{};
  return <String, Object?>{'s$to': fromData, 's$from': toData};
}

/// The room as stored in the database (`meta` and `seats`), read the way
/// every screen sees it. Wrong or missing values fall back to the defaults
/// instead of breaking the room.
RoomInfo roomInfoFrom(Object? meta, Object? seatsValue) {
  final m = rawMap(meta);
  if (m == null) return const RoomInfo();
  final seatsMap = rawMap(seatsValue);
  final players = rawInt(m['players'], 2) == 4 ? 4 : 2;
  final levelName = rawText(m['level'], AiLevel.medium.name);
  final seats = <RoomSeat>[];
  for (var i = 0; i < players; i++) {
    final s = rawMap(seatsMap?['s$i']);
    seats.add(
      s == null
          ? const RoomSeat()
          : RoomSeat(
              uid: s['uid'] is String ? s['uid'] as String : null,
              name: cleanName(s['name']),
              bot: s['bot'] == true,
              online: s['online'] == true,
              botIndex: rawInt(s['botIndex'], -1),
              pic: rawText(s['pic'], ''),
              frame: rawText(s['frame'], ''),
              back: rawText(s['back'], ''),
            ),
    );
  }
  return RoomInfo(
    exists: true,
    hostUid: rawText(m['host'], ''),
    players: players,
    status: rawText(m['status'], 'lobby'),
    hostOnline: m['hostOnline'] != false,
    level: AiLevel.values.firstWhere((l) => l.name == levelName, orElse: () => AiLevel.medium),
    turnSeconds: rawInt(m['turn'], 0),
    standIns: <int>[
      if (m['bots'] is List)
        for (final x in m['bots'] as List)
          if (x is num && x >= 0 && x < players) x.toInt(),
    ],
    seats: seats,
    seatChoice: m['seatChoice'] != false,
  );
}

/// What the host writes for every guest after each change (`views/s<seat>`),
/// by seat: the state as that seat may see it (the other hands and the deck
/// hidden, turned so that the guest sits at seat 0), and what just happened
/// (with the real seat numbers, see [translateHostEvent]).
Map<int, Map<String, Object?>> hostViews(GameController c, int version) {
  final state = c.state;
  final move = c.lastMove;
  final pastra = c.pastraEvent;
  final quad = c.quadAlert;
  final deadline = state.phase == GamePhase.roundOver ? c.readyDeadline : null;
  final ev = jsonEncode(<String, Object?>{
    if (move != null) 'move': <String, Object?>{'id': move.id, 'seat': move.seat, 'card': move.card, 'cap': move.captured},
    if (pastra != null) 'pastra': <String, Object?>{'id': pastra.id, 'seat': pastra.seat, 'pts': pastra.points},
    if (quad != null) 'quad': <String, Object?>{'id': quad.id, 'seat': quad.seat, 'cards': quad.cards},
    'leftover': c.leftoverSeat,
    // After a round: who is ready for the next one, and how long the host
    // still waits for the others.
    if (deadline != null) ...<String, Object?>{
      'ready': c.readySeats.toList()..sort(),
      'readyLeft': max(0, deadline.difference(DateTime.now()).inMilliseconds),
    },
  });
  return <int, Map<String, Object?>>{
    for (var i = 1; i < c.seats.length; i++)
      if (c.seats[i].isRemote)
        i: <String, Object?>{
          'v': version,
          's': jsonEncode(rotateStateFor(state.redactedFor(i), i).toJson()),
          'e': ev,
        },
  };
}

/// A guest reads the host's view [raw]: null when it is not newer than
/// [after] (the last one shown) or cannot be read.
({int version, GameState state, Object? events})? readHostView(Object? raw, int after) {
  final m = rawMap(raw);
  if (m == null) return null;
  final v = rawInt(m['v'], 0);
  if (v <= after) return null;
  try {
    final state = GameState.fromJson(Map<String, dynamic>.from(jsonDecode(m['s'] as String) as Map));
    if (!_isTable(state)) return null;
    return (version: v, state: state, events: m['e']);
  } catch (_) {
    return null;
  }
}

/// Whether [s] can be shown at all: two or four seats, two teams, and only
/// cards that exist (-1 = a hidden card, in the other hands and the deck).
bool _isTable(GameState s) {
  final n = s.numPlayers;
  bool seat(int x) => x >= 0 && x < n;
  bool cards(Iterable<int> list, {bool hidden = false}) => list.every((c) => c >= (hidden ? -1 : 0) && c < Cards.deckSize);
  return (n == 2 || n == 4) &&
      seat(s.current) &&
      seat(s.dealer) &&
      s.hands.length == n &&
      s.piles.length == 2 &&
      s.pastraCards.length == 2 &&
      s.pastraPoints.length == 2 &&
      s.pileSeat.length == 2 &&
      s.scores.length == 2 &&
      cards(s.hands.first) &&
      s.hands.skip(1).every((h) => cards(h, hidden: true)) &&
      cards(s.deck, hidden: true) &&
      cards(s.table) &&
      s.piles.every(cards) &&
      s.pastraCards.every(cards) &&
      cards(s.exposed);
}

/// Seat numbers in the host's message [raw] are the real ones; a guest on
/// [mySeat] uses numbers seen from their seat. Entries with a seat that
/// cannot be read are left out.
Map<String, dynamic>? translateHostEvent(Object? raw, int mySeat, int players) {
  if (raw is! String) return null;
  final Map<String, dynamic> ev;
  try {
    ev = Map<String, dynamic>.from(jsonDecode(raw) as Map);
  } catch (_) {
    return null;
  }
  int? tr(Object? seat) => seat is num ? rotateSeat(seat.toInt(), mySeat, players) : null;
  final out = <String, dynamic>{};
  for (final key in <String>['move', 'pastra', 'quad']) {
    final m = rawMap(ev[key]);
    final seat = tr(m?['seat']);
    if (m != null && seat != null) out[key] = <String, dynamic>{...m, 'seat': seat};
  }
  final lo = tr(ev['leftover']);
  if (lo != null) out['leftover'] = lo;
  final ready = ev['ready'];
  if (ready is List) {
    out['ready'] = <int>[
      for (final seat in ready)
        if (tr(seat) case final int s when s >= 0 && s < players) s,
    ]..sort();
  }
  final left = ev['readyLeft'];
  if (left is num) out['readyLeft'] = left.toInt();
  return out;
}

/// The players of the table as a guest on [mySeat] sees them (they are on
/// seat 0): people and the host's bots, with the level the host gives them.
List<SeatInfo> guestSeats(RoomInfo info, int mySeat, int n) {
  final seats = <SeatInfo>[const SeatInfo.human()];
  for (var i = 1; i < n; i++) {
    final real = (i + mySeat) % n;
    final rs = real < info.seats.length ? info.seats[real] : const RoomSeat();
    if (rs.bot || rs.uid == null) {
      final botLevel = (real == 2 && !info.level.atLeast(AiLevel.medium)) ? AiLevel.medium : info.level;
      seats.add(SeatInfo.bot(botLevel, rs.botIndex >= 0 ? rs.botIndex : real));
    } else {
      seats.add(SeatInfo.remote(rs.name, pic: rs.pic, frame: rs.frame, back: rs.back));
    }
  }
  return seats;
}

/// The host reads what a guest sent ([raw], `moves/s<seat>`): a card to
/// play, or "ready" after a round. Null when it is not newer than [after]
/// (the last one taken) or holds neither.
({int n, int? card, int? ready})? readSeatMessage(Object? raw, int after) {
  final m = rawMap(raw);
  if (m == null) return null;
  final n = rawInt(m['n'], 0);
  final card = m['card'];
  final ready = m['ready'];
  if (n <= after || (card is! num && ready is! num)) return null;
  return (n: n, card: card is num ? card.toInt() : null, ready: ready is num ? ready.toInt() : null);
}
