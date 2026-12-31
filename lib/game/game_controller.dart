import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../engine/cards.dart';
import '../engine/game_state.dart';
import '../engine/pastra_ai.dart';
import '../engine/pastra_engine.dart';
import '../engine/rules.dart';
import '../engine/move_review.dart';
import 'achievements.dart';
import 'app_settings.dart';
import 'economy.dart';
import 'freeze_log.dart';
import 'haptics.dart';
import 'match_history.dart';
import 'online_link.dart';
import 'progression.dart';
import 'quests.dart';
import 'seats.dart';
import 'sound.dart';

/// A card that was just played and is about to capture [captured].
class PendingPlay {
  final int seat;
  final int card;
  final List<int> captured;

  const PendingPlay(this.seat, this.card, this.captured);
}

/// The latest card played, shown for a moment next to that player.
class LastMove {
  final int id;
  final int seat;
  final int card;
  final bool captured;

  const LastMove(this.id, this.seat, this.card, this.captured);
}

/// Four of a kind in one hand: shown to everybody, then the cards are dealt again.
class QuadAlert {
  final int id;
  final int seat;
  final List<int> cards;

  const QuadAlert(this.id, this.seat, this.cards);
}

/// Shown as the big "ΠΑΣΤΡΑ!" banner.
class PastraEvent {
  final int id;
  final int seat;
  final int points;

  /// Made with a jack (a bigger celebration).
  final bool jack;

  const PastraEvent(this.id, this.seat, this.points, {this.jack = false});
}

/// Drives one game: human input, bot turns, deals, scoring and saving.
/// The UI only reads the fields and calls the public methods.
class GameController extends ChangeNotifier {
  GameController({
    required this.settings,
    required this.seats,
    required GameState state,
    this.link,
    this.isGuest = false,
    this.hostTurnSeconds = 0,
    this.tournament = false,
  })  : _state = state,
        _levelAtStart = settings.playerLevel,
        _chipsAtStart = settings.chips,
        _diamondsAtStart = settings.diamonds {
    if (isGuest) _state = _stabilize(_state, null);
    // An online table with an entry fee: everybody pays when the game starts.
    if (stake > 0) _stakePaid = settings.spend(chips: stake, notify: false);
  }

  /// Balances when this game started (the summary shows the difference).
  final int _chipsAtStart;
  final int _diamondsAtStart;

  /// The entry fee of this online table (0 = free).
  int get stake => link?.stake ?? 0;
  bool _stakePaid = false;

  /// Chips for the result of a finished game: the pot share at an online
  /// table, a small reward for beating the computer offline.
  void _payResult({required bool won, required AiLevel level}) {
    if (!won || !Economy.enabled) return;
    if (link != null) {
      if (_stakePaid) settings.addWallet(chips: Economy.payout(stake), notify: false);
    } else if (!tournament) {
      settings.addWallet(chips: Economy.offlineWin(level), notify: false);
    }
  }

  GameXp _gain(int levelAfter) => GameXp(
        amount: _gameXp,
        levelBefore: _levelAtStart,
        levelAfter: levelAfter,
        chips: settings.chips - _chipsAtStart,
        diamonds: settings.diamonds - _diamondsAtStart,
      );

  /// The player's level when this game started (for the level-up message).
  final int _levelAtStart;

  /// Called when a game of the local player is over and their XP changed
  /// (the app uses it to update the online leaderboard).
  static void Function(AppSettings settings)? onGameFinished;

  /// XP earned in this game so far.
  int _gameXp = 0;

  /// Set when the game is over: what it gave the local player.
  GameXp? xpGain;

  /// A match of the offline tournament: not saved as a normal game, and the
  /// summary panel just continues to the bracket.
  final bool tournament;

  /// Online connection (null in a local game).
  final OnlineLink? link;

  /// Online guest: the host runs the game, this controller only shows the
  /// states it receives and sends the player's moves.
  final bool isGuest;

  /// Online guest: the host's time limit per move (0 = none).
  final int hostTurnSeconds;

  bool get isOnline => link != null;

  /// Online host (runs the game; guests only see it).
  bool get isHostOfLink => link != null && !isGuest;

  /// Grows every time the game state changes (the online host publishes
  /// the new state when it sees a new value).
  int stateVersion = 0;

  /// The local player always sits on seat 0.
  static const int humanSeat = 0;

  factory GameController.newGame(AppSettings settings, {required int players, required AiLevel level}) {
    final state = PastraEngine.newGame(
      rules: settings.rules,
      numPlayers: players,
    );
    return GameController(
      settings: settings,
      seats: SeatInfo.lineup(players, level),
      state: state,
    );
  }

  /// One match of the offline tournament against a bot with this name.
  factory GameController.tournamentMatch(
    AppSettings settings, {
    required AiLevel level,
    required int botIndex,
    PastraRules? rules,
  }) {
    final state = PastraEngine.newGame(rules: rules ?? settings.rules, numPlayers: 2);
    return GameController(
      settings: settings,
      seats: <SeatInfo>[const SeatInfo.human(), SeatInfo.bot(level, botIndex)],
      state: state,
      tournament: true,
    );
  }

  /// A match of an online cup played on this device (only bots besides the
  /// local player, who sits on seat 0).
  /// The same table again: the bots of a game in the match history.
  factory GameController.rematch(AppSettings settings, MatchRecord record) {
    final state = PastraEngine.newGame(rules: settings.rules, numPlayers: record.players);
    return GameController(settings: settings, seats: record.rematchSeats(), state: state);
  }

  factory GameController.cupLocal(AppSettings settings, {required List<SeatInfo> seats, required PastraRules rules}) {
    final state = PastraEngine.newGame(rules: rules, numPlayers: seats.length);
    return GameController(settings: settings, seats: seats, state: state, tournament: true);
  }

  /// Restores the saved game, or returns null if there is none / it is broken.
  static GameController? fromSaved(AppSettings settings) {
    final raw = settings.savedGame;
    if (raw == null) return null;
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      final state = GameState.fromJson(Map<String, dynamic>.from(json['state'] as Map));
      final seats = (json['seats'] as List)
          .map((e) => SeatInfo.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      if (seats.length != state.numPlayers || state.phase == GamePhase.gameOver) return null;
      return GameController(settings: settings, seats: seats, state: state);
    } catch (_) {
      return null;
    }
  }

  final AppSettings settings;
  final List<SeatInfo> seats;
  final Random _rng = Random();
  GameState _state;

  GameState get state => _state;

  /// Card the human has tapped once (preview shown, tap again to play).
  int? selected;

  /// Card on its way to capture (shown on the table for a moment).
  PendingPlay? pending;

  PastraEvent? pastraEvent;

  /// The cards of a pastra (the ones that lay on the table, and the card that
  /// took them) while it is celebrated: they count already, but they are
  /// still shown where they lay, and nobody plays until they are gone.
  PendingPlay? held;

  /// How long a pastra is celebrated, and how long its cards stay for it.
  Duration get pastraTime => _duration(1500);
  static const int _heldFor = 1250;

  /// Void deal being announced right now.
  QuadAlert? quadAlert;

  /// Seat whose team just received the leftover table cards.
  int? leftoverSeat;

  LastMove? lastMove;

  /// Toasts of finished daily quests are `q:<quest id>`.
  static const String questToastPrefix = 'q:';

  /// Achievement being announced right now (id), then the waiting ones.
  String? achievementToast;
  final List<String> _toastQueue = <String>[];
  bool _toastRunning = false;

  /// Largest lead the other team had after a round of this game.
  int _maxDeficit = 0;

  /// Pastras the local player made in this round (for the statistics).
  int _roundPastras = 0;

  /// Pastras of the local player in this game (for the statistics).
  int _gamePastras = 0;

  /// Better plays the local player missed (the review after the game).
  final List<MissedChance> misses = <MissedChance>[];

  /// Hints asked for in this game.
  int hintsUsed = 0;

  /// The card the hint suggests right now (glows in the hand).
  int? hintCard;
  int _roundJackPastras = 0;
  Timer? _warnTimer;

  /// Pile game, start of a round: how many of the four opening cards have
  /// been dealt so far (null = all of them). The others are still drawn on
  /// the deck.
  int? tableShown;

  /// The four cards a round opens with lie open at least this long (ms, from
  /// the last one dealt) before somebody else's card goes onto them.
  static const int openingTime = 2200;

  /// Ends when the opening cards have been seen (null: something was played).
  /// Who starts themselves has looked and does not wait; online every device
  /// waits for its own player.
  Future<void>? _openingSeen;

  /// Pile game: card that is still flying onto the pile. Until it lands the
  /// card below it keeps its face, so nothing disappears too early.
  int? landing;

  /// Changes every time a player's turn starts (the UI restarts the
  /// countdown when it changes).
  int turnId = 0;
  Timer? _turnTimer;

  /// Time each player has for a move, or null without a limit.
  Duration? get turnLimit {
    final secs = isGuest ? hostTurnSeconds : settings.turnSeconds;
    return secs > 0 ? Duration(seconds: secs) : null;
  }

  int _eventCounter = 0;
  bool _busy = false;
  bool _started = false;
  bool _disposed = false;

  /// Online guest: a move was sent and the host has not answered yet.
  bool _sent = false;
  Timer? _sentTimer;

  /// Online host: seat whose move we are waiting for.
  int? _awaitingRemote;
  /// Host: seats whose player lost the connection (shown on the name plate).
  final Set<int> offlineSeats = <int>{};

  /// Online: seats of people who are gone (lost the connection or left the
  /// game) and are played by a bot until they come back. The host decides;
  /// guests learn it from the room ([setStandIns]).
  final Set<int> standIns = <int>{};

  /// Seconds offline before a bot takes over the seat.
  static const int standInAfter = 4;

  /// Online, after a round: how long the table waits for everybody's
  /// "ready" before the next round starts anyway (nobody waits forever for
  /// a phone left on the table).
  static const Duration readyWait = Duration(seconds: 30);

  /// Host: seats whose player said they are ready for the next round.
  final Set<int> _readyPressed = <int>{};

  /// Guest: the ready seats the host sent (screen numbering).
  Set<int> _hostReady = <int>{};

  /// Guest: the round after which the local player said "ready".
  int _readyRound = -1;

  /// Online, after a round: when the next round starts anyway (null when
  /// nobody is waiting).
  DateTime? readyDeadline;

  /// Online, after a round: the seats that are ready for the next one
  /// (screen numbering). Bots, and seats a bot stands in for, always are.
  Set<int> get readySeats {
    if (link == null || _state.phase != GamePhase.roundOver) return const <int>{};
    if (isGuest) return <int>{..._hostReady, if (_readyRound == _state.round) humanSeat};
    return <int>{
      for (var i = 0; i < seats.length; i++)
        if (_readyPressed.contains(i) || _autoReady(i)) i,
    };
  }

  /// Whether the local player said they are ready for the next round.
  bool get iAmReady => readySeats.contains(humanSeat);

  bool _autoReady(int seat) => seat != humanSeat && (seats[seat].isBot || standIns.contains(seat));
  final Map<int, int> _offlineSecs = <int, int>{};
  Timer? _presenceTimer;
  Timer? _autoNextTimer;
  final Map<int, int> _queuedMoves = <int, int>{};

  /// Online guest: the host left, the game cannot continue.
  bool onlineClosed = false;

  void markOnlineClosed() {
    if (onlineClosed) return;
    onlineClosed = true;
    _notify();
  }

  int get numPlayers => _state.numPlayers;

  bool get isTeamGame => _state.numPlayers == 4;

  bool get busy => _busy;

  bool get isHumanTurn =>
      _state.phase == GamePhase.playing &&
      !_busy &&
      pending == null &&
      held == null &&
      _state.current == humanSeat &&
      !_sent &&
      _state.hands[humanSeat].isNotEmpty;

  /// A bot is choosing its card right now.
  bool get botThinking =>
      _busy &&
      pending == null &&
      held == null &&
      tableShown == null &&
      _state.phase == GamePhase.playing &&
      (seats[_state.current].isBot || standIns.contains(_state.current));

  /// Whether the local player may play [card] now (see [PastraEngine.mayPlay]).
  bool mayPlay(int card) => PastraEngine.mayPlay(_state, card);

  /// Not null for a moment after the local player tried a card that may not be
  /// played now: the table shows them the rule (each try has its own number).
  /// Nobody else is told, they would learn what is in the hand.
  int? refused;

  /// How long the rule is shown.
  static const Duration refusedTime = Duration(milliseconds: 3200);

  int _refusals = 0;
  Timer? _refusedTimer;

  void _clearRefused() {
    _refusedTimer?.cancel();
    refused = null;
  }

  /// A card that may not be played now: it stays in the hand, selected.
  void _refuse(int card) {
    selected = card;
    refused = ++_refusals;
    _refusedTimer?.cancel();
    _refusedTimer = Timer(refusedTime, () {
      if (_disposed) return;
      refused = null;
      _notify();
    });
    if (settings.haptics) Haptics.tick();
    _notify();
  }

  MovePreview? get selectedPreview {
    final c = selected;
    if (c == null || !isHumanTurn) return null;
    return PastraEngine.preview(_state, c);
  }

  /// Table cards highlighted on screen: what the pending play takes, or what
  /// the selected card would take.
  Set<int> get highlighted {
    final p = pending ?? held;
    if (p != null) return p.captured.toSet();
    final pv = selectedPreview;
    if (pv != null) return pv.captured.toSet();
    return const <int>{};
  }

  void start() {
    if (_started) return;
    _started = true;
    if (isGuest) {
      _notify();
      return;
    }
    if (PastraEngine.needsDeal(_state) || PastraEngine.roundCardsExhausted(_state)) {
      _busy = true;
      _afterMove();
    } else {
      _afterRoundStart();
    }
  }

  /// A round has just been dealt: opening animation, void-deal notice, then play.
  void _afterRoundStart() {
    _openingSeen = null;
    if (!_state.rules.isPile && PastraEngine.isOpeningPosition(_state)) _openingSeen = _wait(_dealtAtOnce + openingTime);
    if (_isFreshRound) {
      _revealOpening();
    } else if (_state.quads.isNotEmpty) {
      _busy = true;
      _showQuads().then((_) {
        if (_disposed) return;
        _busy = false;
        _notify();
        _scheduleBot();
      });
    } else {
      _notify();
      _scheduleBot();
    }
  }

  /// Announces the deals that were void (four of a kind): the hand is shown
  /// to everybody for a few seconds.
  Future<void> _showQuads() async {
    if (_state.quads.isEmpty) return;
    final list = List<QuadEvent>.of(_state.quads);
    _state.quads = <QuadEvent>[];
    for (final q in list) {
      if (_disposed) return;
      quadAlert = QuadAlert(++_eventCounter, q.seat, q.cards);
      stateVersion++;
      SoundFx.instance.play(Sfx.pastra);
      if (settings.haptics) Haptics.big();
      _notify();
      await _wait(4200);
      quadAlert = null;
      stateVersion++;
      _notify();
    }
  }

  /// Pile game, nothing played yet in this round.
  bool get _isFreshRound => _state.rules.isPile && PastraEngine.isOpeningPosition(_state);

  /// Deals the opening cards one by one, face up and side by side. They stay
  /// like that (the rightmost is the top card) until the first card is
  /// played; then they are gathered into the pile.
  Future<void> _revealOpening() async {
    FreezeLog.note('deal, round ${_state.round}');
    _busy = true;
    tableShown = 0;
    SoundFx.instance.play(Sfx.shuffle, volume: 0.8);
    _notify();
    await _wait(settings.sound ? 1000 : 400);
    final n = _state.table.length;
    for (var i = 1; i <= n; i++) {
      if (_disposed) return;
      tableShown = i;
      SoundFx.instance.play(Sfx.deal);
      _notify();
      if (i == n) _openingSeen = _wait(openingTime);
      await _wait(i == n ? 450 : 330);
    }
    if (_disposed) return;
    tableShown = null;
    _notify();
    await _showQuads();
    if (_disposed) return;
    _busy = false;
    _notify();
    _scheduleBot();
  }

  /// Sums game: the cards of a new round fly to the table together (ms).
  static const int _dealtAtOnce = 700;

  Duration _duration(int ms) => Duration(milliseconds: settings.fastAnimations ? (ms * 0.55).round() : ms);

  Future<void> _wait(int ms) => Future<void>.delayed(_duration(ms));

  // ---------------------------------------------------------------- input

  void tapHandCard(int card) {
    if (!isHumanTurn || !_state.hands[humanSeat].contains(card)) return;
    if (selected == card) {
      mayPlay(card) ? _play(card) : _refuse(card);
      return;
    }
    _clearRefused();
    selected = card;
    if (settings.haptics) Haptics.tick();
    _notify();
  }

  /// Shows what [card] would take (used when a drag starts).
  void select(int card) {
    if (!isHumanTurn || !_state.hands[humanSeat].contains(card) || selected == card) return;
    _clearRefused();
    selected = card;
    if (settings.haptics) Haptics.tick();
    _notify();
  }

  /// Plays [card] right away (a card dragged onto the table).
  void playCard(int card) {
    if (!isHumanTurn || !_state.hands[humanSeat].contains(card)) return;
    mayPlay(card) ? _play(card) : _refuse(card);
  }

  /// Remembers a clearly better play the local player missed.
  void _review(int card) {
    try {
      final miss = MoveReview.review(_state, card);
      if (miss != null) misses.add(miss);
    } catch (_) {}
  }

  /// Offline: suggests a card (the strong computer's choice) and selects it
  /// so that what it takes lights up.
  void showHint() {
    FreezeLog.note('hint');
    if (!isHumanTurn || isOnline) return;
    final hand = _state.hands[humanSeat];
    if (hand.isEmpty) return;
    var card = PastraAI.chooseCard(_state.copy(), AiLevel.hard, _rng);
    if (!hand.contains(card)) card = PastraEngine.playable(_state).first;
    hintsUsed++;
    hintCard = card;
    selected = card;
    if (settings.haptics) Haptics.tick();
    _notify();
  }

  void clearSelection() {
    if (selected == null) return;
    selected = null;
    _notify();
  }

  void playSelected() {
    final c = selected;
    if (c != null && isHumanTurn) playCard(c);
  }

  // ----------------------------------------------------------------- flow

  Future<void> _play(int card) async {
    _clearRefused();
    if (isGuest) {
      _guestPlay(card);
      return;
    }
    _busy = true;
    _turnTimer?.cancel();
    _turnTimer = null;
    _warnTimer?.cancel();
    _warnTimer = null;
    final seat = _state.current;
    if (seat != humanSeat) await _openingSeen;
    if (_disposed) return;
    _openingSeen = null;
    final pv = PastraEngine.preview(_state, card);
    FreezeLog.note('seat $seat plays${pv.isPastra ? ' (pastra)' : pv.isCapture ? ' (takes ${pv.captured.length})' : ''}');
    if (seat == humanSeat) _review(card);
    selected = null;
    hintCard = null;
    if (pv.isCapture) {
      pending = PendingPlay(seat, card, pv.captured);
      _notify();
      await _wait(380);
      if (_disposed) return;
    }
    final lying = List<int>.of(_state.table);
    final result = PastraEngine.applyMove(_state, card);
    stateVersion++;
    pending = null;
    landing = result.isCapture ? null : card;
    lastMove = LastMove(++_eventCounter, seat, card, result.isCapture);
    if (result.isPastra) {
      final event = PastraEvent(++_eventCounter, seat, result.pastraPoints, jack: Cards.isJack(card));
      pastraEvent = event;
      held = PendingPlay(seat, card, lying);
      SoundFx.instance.play(event.jack ? Sfx.jackPastra : Sfx.pastra);
      if (settings.haptics) Haptics.big();
      if (seat == humanSeat) {
        _roundPastras++;
        _gamePastras++;
        if (Cards.isJack(card)) _roundJackPastras++;
      }
      _clearEventLater(event.id);
    } else {
      SoundFx.instance.play(result.isCapture ? Sfx.capture : Sfx.play);
      if (settings.haptics) {
        if (result.isCapture) {
          Haptics.capture();
        } else {
          Haptics.play();
        }
      }
    }
    _notify();
    if (held != null) {
      await _wait(_heldFor);
      if (_disposed) return;
      held = null;
      _notify();
    }
    await _wait(300);
    if (_disposed) return;
    if (landing != null) {
      landing = null;
      _notify();
    }
    await _afterMove();
  }

  Future<void> _afterMove() async {
    if (PastraEngine.needsDeal(_state)) {
      await _wait(200);
      if (_disposed) return;
      PastraEngine.dealHands(_state);
      stateVersion++;
      SoundFx.instance.play(Sfx.deal);
      _notify();
      await _showQuads();
      if (_disposed) return;
      await _wait(450);
      if (_disposed) return;
    } else if (PastraEngine.roundCardsExhausted(_state)) {
      await _wait(300);
      if (_disposed) return;
      if (_state.table.isNotEmpty) {
        leftoverSeat = _state.lastCapturer >= 0 ? _state.lastCapturer : _state.dealer;
        PastraEngine.collectLeftovers(_state);
        stateVersion++;
        _notify();
        await _wait(1100);
        if (_disposed) return;
        leftoverSeat = null;
      }
      PastraEngine.scoreRound(_state);
      stateVersion++;
      final ourTeam = GameState.teamOf(humanSeat);
      final ours = _state.lastResult?.teams[ourTeam];
      settings.recordRound(
        score: ours?.total ?? 0,
        pastras: _roundPastras,
        jackPastras: _roundJackPastras,
      );
      final roundXp = Progression.roundXp(pastras: _roundPastras, jackPastras: _roundJackPastras);
      _gameXp += roundXp;
      settings.addXp(roundXp);
      final roundFacts = RoundFacts(
        score: ours?.total ?? 0,
        pastras: _roundPastras,
        jackPastras: _roundJackPastras,
        goodCards: (ours?.twoOfClubs ?? false) && (ours?.tenOfDiamonds ?? false),
      );
      _roundPastras = 0;
      _roundJackPastras = 0;
      lastMove = null;
      final deficit = _state.scores[1 - ourTeam] - _state.scores[ourTeam];
      if (deficit > _maxDeficit) _maxDeficit = deficit;
      GameFacts? gameFacts;
      FreezeLog.note(_state.phase == GamePhase.gameOver ? 'game over' : 'round over');
      if (_state.phase == GamePhase.gameOver) {
        final won = _state.winner == ourTeam;
        settings.recordGame(
          won: won,
          players: _state.numPlayers,
          level: seats[1].level,
          online: link != null,
          pastras: _gamePastras,
        );
        settings.addMatch(_matchRecord(won));
        final endXp = Progression.gameXp(won: won, level: seats[1].level);
        _gameXp += endXp;
        final lv = settings.addXp(endXp);
        _payResult(won: won, level: seats[1].level);
        xpGain = _gain(lv.after);
        settings.walletChanged();
        onGameFinished?.call(settings);
        gameFacts = GameFacts(
          won: won,
          level: seats[1].level,
          players: _state.numPlayers,
          rounds: _state.round,
          target: _state.rules.targetScore,
          maxDeficit: _maxDeficit,
        );
        SoundFx.instance.play(won ? Sfx.win : Sfx.lose);
        if (settings.haptics && won) Haptics.big();
        unawaited(settings.clearSavedGame());
      }
      final over = gameFacts != null;
      final questsDone = settings.questEvent(QuestEvent(
        pastras: roundFacts.pastras,
        jackPastras: roundFacts.jackPastras,
        rounds: 1,
        roundScore: roundFacts.score,
        goodCards: roundFacts.goodCards,
        gameOver: over,
        won: gameFacts?.won ?? false,
        online: link != null,
        players: _state.numPlayers,
        level: link == null ? seats[1].level : null,
      ));
      _announce(<String>[
        ...settings.unlockAchievements(
          earnedAchievements(settings.stats, round: roundFacts, game: gameFacts),
        ),
        for (final id in questsDone) '$questToastPrefix$id',
      ]);
      if (_state.phase != GamePhase.gameOver) _save();
      _busy = false;
      if (link != null && _state.phase == GamePhase.roundOver) {
        // Online: the next round starts when everybody is ready, or when
        // the time is up.
        _readyPressed.clear();
        readyDeadline = DateTime.now().add(readyWait);
        _autoNextTimer?.cancel();
        _autoNextTimer = Timer(readyWait, nextRound);
        // A new version, so that the guests learn who is ready and how
        // long the table waits.
        stateVersion++;
      }
      _notify();
      return;
    }
    _busy = false;
    _save();
    _notify();
    _scheduleBot();
  }

  void _scheduleBot() {
    if (_disposed || _busy || _state.phase != GamePhase.playing) return;
    _beginTurn();
    final seat = _state.current;
    if (seats[seat].isRemote) {
      _waitForRemote(seat);
      return;
    }
    if (!seats[seat].isBot) return;
    _busy = true;
    _notify();
    _runBot(seat);
  }

  bool _timerPaused = false;

  /// Offline: the countdown stops while the "leave?" question or the rules
  /// are open (no card is played for the player meanwhile). Online games go on.
  void pauseTurnTimer() {
    if (link != null || _disposed) return;
    _turnTimer?.cancel();
    _turnTimer = null;
    _warnTimer?.cancel();
    _warnTimer = null;
    _timerPaused = true;
  }

  /// Starts the countdown again (from the full time) after [pauseTurnTimer].
  void resumeTurnTimer() {
    if (!_timerPaused || _disposed) return;
    _timerPaused = false;
    if (!isHumanTurn) return;
    _beginTurn(sound: false);
    _notify();
  }

  /// A new turn: restart the countdown. When the human runs out of time a
  /// card is played for them (the selected one, or a sensible choice).
  void _beginTurn({bool sound = true}) {
    turnId++;
    _turnTimer?.cancel();
    _turnTimer = null;
    _warnTimer?.cancel();
    _warnTimer = null;
    if (sound && seats[_state.current].isHuman) SoundFx.instance.play(Sfx.turn, volume: 0.7);
    final limit = turnLimit;
    if (limit == null || seats[_state.current].isBot) return;
    if (limit.inSeconds > 5) {
      final warnId = turnId;
      _warnTimer = Timer(limit - const Duration(seconds: 5), () {
        if (!_disposed && warnId == turnId && isHumanTurn) SoundFx.instance.play(Sfx.tick);
      });
    }
    final id = turnId;
    _turnTimer = Timer(limit, () {
      if (_disposed || id != turnId) return;
      final cur = _state.current;
      if (seats[cur].isRemote) {
        _remoteFallback(cur);
        return;
      }
      if (!isHumanTurn) return;
      final hand = _state.hands[humanSeat];
      final pick = selected != null && hand.contains(selected) && mayPlay(selected!)
          ? selected!
          : PastraAI.chooseCard(_state.copy(), AiLevel.medium, _rng);
      _play(pick);
    });
  }

  Future<void> _runBot(int seat) async {
    final level = seats[seat].level;
    await _wait(level.searches ? 450 : 700);
    if (_disposed) return;
    final snapshot = _state.copy();
    final seed = _rng.nextInt(1 << 30);
    final thinking = Stopwatch()..start();
    FreezeLog.note('bot on seat $seat (${level.name}) thinks');
    int card;
    try {
      if (!level.searches) {
        card = PastraAI.chooseCard(snapshot, level, Random(seed));
      } else if (kIsWeb) {
        // No isolates on the web: the search runs in slices between frames.
        card = await PastraAI.chooseCardSliced(snapshot, level, Random(seed));
      } else {
        card = await _chooseInBackground(snapshot, level, seed);
      }
    } catch (_) {
      card = PastraAI.chooseCard(snapshot, level, Random(seed));
    }
    if (_disposed) return;
    FreezeLog.note('bot chose in ${thinking.elapsedMilliseconds} ms');
    if (!_state.hands[seat].contains(card)) card = PastraEngine.playable(_state).first;
    await _play(card);
  }

  /// Runs a searching bot (hard and stronger) on a background isolate.
  static Future<int> _chooseInBackground(GameState snapshot, AiLevel level, int seed) {
    return compute<_BotTask, int>(_runBotTask, _BotTask(snapshot, level, seed));
  }

  static int _runBotTask(_BotTask t) => PastraAI.chooseCard(t.state, t.level, Random(t.seed));

  /// Starts the next round after the summary.
  void nextRound() {
    if (isGuest) return;
    if (_state.phase != GamePhase.roundOver || _busy) return;
    _autoNextTimer?.cancel();
    _readyPressed.clear();
    readyDeadline = null;
    PastraEngine.startNextRound(_state);
    stateVersion++;
    selected = null;
    _save();
    _afterRoundStart();
  }

  /// Shows newly unlocked achievements one after another (in the background).
  void _announce(List<String> ids) {
    if (ids.isNotEmpty) FreezeLog.note('toast ${ids.join(', ')}');
    unawaited(_announceAll(ids));
  }

  Future<void> _announceAll(List<String> ids) async {
    _toastQueue.addAll(ids);
    if (_toastRunning) return;
    _toastRunning = true;
    while (_toastQueue.isNotEmpty && !_disposed) {
      achievementToast = _toastQueue.removeAt(0);
      _notify();
      await Future<void>.delayed(const Duration(milliseconds: 2800));
    }
    if (_disposed) return;
    achievementToast = null;
    _toastRunning = false;
    _notify();
  }

  void _clearEventLater(int id) {
    Future<void>.delayed(pastraTime, () {
      if (_disposed || pastraEvent?.id != id) return;
      pastraEvent = null;
      notifyListeners();
    });
  }

  /// Saves now (for example when leaving before any move).
  void saveNow() => _save();

  void _save() {
    if (tournament || link != null || _state.phase == GamePhase.gameOver) return;
    settings.saveGame(jsonEncode(toJson()));
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'seats': seats.map((s) => s.toJson()).toList(),
        'state': _state.toJson(),
      };

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  // --------------------------------------------------------------- online

  /// Host: the player on [seat] wants to play [card].
  void submitRemoteMove(int seat, int card) {
    if (_disposed || isGuest) return;
    if (_state.phase != GamePhase.playing || _state.current != seat) return;
    // (An app from before the rule, or a changed one, may still try a single
    // jack: it stays in their hand, and they play another card.)
    if (!_state.hands[seat].contains(card) || !PastraEngine.mayPlay(_state, card)) return;
    if (_awaitingRemote != seat) {
      // The move came in before we started waiting (the host is still
      // finishing the previous animation): keep it for a moment.
      _queuedMoves[seat] = card;
      return;
    }
    offlineSeats.remove(seat);
    _stopWaiting();
    _busy = true;
    _play(card);
  }

  /// Online, after a round: the local player is ready for the next one.
  /// The next round starts when everybody is (see [readySeats]).
  void readyUp() {
    if (_disposed || link == null || _state.phase != GamePhase.roundOver || iAmReady) return;
    if (isGuest) {
      _readyRound = _state.round;
      link?.sendReady(_state.round);
      _notify();
      return;
    }
    _readyPressed.add(humanSeat);
    stateVersion++;
    _notify();
    _startWhenAllReady();
  }

  /// Host: the player on [seat] is ready after round [round] (an older
  /// round's message is ignored).
  void remoteReady(int seat, int round) {
    if (_disposed || isGuest || _state.phase != GamePhase.roundOver || round != _state.round) return;
    if (seat <= humanSeat || seat >= seats.length || !seats[seat].isRemote || !_readyPressed.add(seat)) return;
    stateVersion++;
    _notify();
    _startWhenAllReady();
  }

  /// Host: everybody is ready: a moment to see the last ring light up,
  /// then the next round.
  void _startWhenAllReady() {
    if (!isHostOfLink || _state.phase != GamePhase.roundOver) return;
    if (readySeats.length < seats.length) return;
    _autoNextTimer?.cancel();
    _autoNextTimer = Timer(const Duration(milliseconds: 700), nextRound);
  }

  void _waitForRemote(int seat) {
    _awaitingRemote = seat;
    final queued = _queuedMoves.remove(seat);
    if (queued != null && _state.hands[seat].contains(queued)) {
      submitRemoteMove(seat, queued);
      return;
    }
    _watchPresence();
    // Gone: the bot standing in plays at once.
    if (standIns.contains(seat)) {
      _remoteFallback(seat);
      return;
    }
    _notify();
  }

  void _stopWaiting() {
    _awaitingRemote = null;
  }

  /// Host: once a second, who of the people at the table is connected. A
  /// player offline for [standInAfter] seconds gets a bot in their seat
  /// until they are back; then the seat is theirs again.
  void _watchPresence() {
    if (!isHostOfLink || _presenceTimer != null || _disposed) return;
    _presenceTimer = Timer.periodic(const Duration(seconds: 1), (_) => checkPresence());
  }

  /// One presence check (public for tests).
  @visibleForTesting
  void checkPresence() {
    if (_disposed || !isHostOfLink) return;
    var changed = false;
    var standInsChanged = false;
    for (var seat = 1; seat < seats.length; seat++) {
      if (!seats[seat].isRemote) continue;
      final online = link?.isRemoteOnline(seat) ?? true;
      if (online) {
        _offlineSecs.remove(seat);
        if (offlineSeats.remove(seat)) changed = true;
        if (standIns.remove(seat)) standInsChanged = true;
      } else {
        if (offlineSeats.add(seat)) changed = true;
        final secs = (_offlineSecs[seat] ?? 0) + 1;
        _offlineSecs[seat] = secs;
        if (secs >= standInAfter && standIns.add(seat)) standInsChanged = true;
      }
    }
    if (standInsChanged) link?.reportStandIns(standIns);
    if (standInsChanged && _state.phase == GamePhase.roundOver) {
      // A seat a bot stands in for is ready: the guests see it, and it may
      // have been the last one.
      stateVersion++;
      _startWhenAllReady();
    }
    if (changed || standInsChanged) _notify();
    final waiting = _awaitingRemote;
    if (waiting != null && standIns.contains(waiting)) _remoteFallback(waiting);
  }

  /// Guest: the seats the host's bots are playing for (our numbering).
  void setStandIns(Iterable<int> seatsNow) {
    final next = seatsNow.toSet();
    if (next.length == standIns.length && next.containsAll(standIns)) return;
    standIns
      ..clear()
      ..addAll(next);
    _notify();
  }

  /// Time ran out or the player is offline: a bot picks the card.
  void _remoteFallback(int seat) {
    if (_disposed || _awaitingRemote != seat || _busy) return;
    _stopWaiting();
    _busy = true;
    _runBot(seat);
  }

  /// Guest: asks the host to play [card].
  void _guestPlay(int card) {
    FreezeLog.note('I play (sent to the host)');
    _review(card);
    selected = null;
    hintCard = null;
    // Show the card on the table at once; the host's answer takes a moment.
    final pv = PastraEngine.preview(_state, card);
    pending = PendingPlay(humanSeat, card, pv.captured);
    _sent = true;
    _sentTimer?.cancel();
    // If the host never answers (move refused), the player may try again.
    _sentTimer = Timer(const Duration(seconds: 4), () {
      if (_disposed || !_sent) return;
      _sent = false;
      pending = null;
      _notify();
    });
    link?.sendMove(card);
    _notify();
  }

  /// Guest: the host sent a new state (already seen from our seat) and,
  /// optionally, what just happened (`move`, `pastra`, `leftover`; seats
  /// already translated to our numbering).
  void applyHostView(GameState next, Map<String, dynamic>? ev) {
    if (_disposed) return;
    FreezeLog.note('view from the host');
    _viewQueue.add(_HostView(next, ev));
    if (!_viewBusy) _drainViews();
  }

  /// Opponents' hidden cards arrive as -1. To animate them like in a local
  /// game every hidden card gets its own negative id, kept stable from one
  /// view to the next (the deck's tail feeds the hands when cards are dealt).
  int _ph = -2;
  final List<_HostView> _viewQueue = <_HostView>[];
  bool _viewBusy = false;

  List<int> _fill(List<int> fresh, List<int> reuse, List<int> pool) {
    final out = <int>[];
    for (final x in fresh) {
      if (x >= 0) {
        out.add(x);
      } else if (reuse.isNotEmpty) {
        out.add(reuse.removeAt(0));
      } else if (pool.isNotEmpty) {
        out.add(pool.removeLast());
      } else {
        out.add(_ph--);
      }
    }
    return out;
  }

  GameState _stabilize(GameState next, GameState? prior) {
    final s = next.copy();
    final deckReuse = <int>[if (prior != null) ...prior.deck.where((x) => x < -1)];
    final pool = <int>[];
    s.deck = _fill(s.deck, deckReuse, pool);
    pool.addAll(deckReuse);
    for (var i = 0; i < s.hands.length; i++) {
      final reuse = <int>[if (prior != null && i < prior.hands.length) ...prior.hands[i].where((x) => x < -1)];
      s.hands[i] = _fill(s.hands[i], reuse, pool);
    }
    return s;
  }

  Future<void> _drainViews() async {
    _viewBusy = true;
    try {
      while (_viewQueue.isNotEmpty && !_disposed) {
        final v = _viewQueue.removeAt(0);
        // Far behind (after a reconnect): skip the animations.
        await _showView(v.state, v.events, _viewQueue.length < 4);
      }
    } finally {
      _viewBusy = false;
    }
  }

  /// Plays the card first (from the hand to the table), then shows the new state.
  Future<void> _showView(GameState next, Map<String, dynamic>? ev, bool animate) async {
    final mv = ev?['move'];
    int? landingCard;
    if (mv is Map) {
      final id = (mv['id'] as num).toInt();
      if (lastMove?.id != id) {
        final seat = (mv['seat'] as num).toInt();
        final card = (mv['card'] as num).toInt();
        final cap = mv['cap'] == true;
        if (!cap) landingCard = card;
        if (animate && seat != humanSeat) await _openingSeen;
        if (_disposed) return;
        _openingSeen = null;
        if (animate &&
            _state.phase == GamePhase.playing &&
            seat >= 0 &&
            seat < _state.hands.length &&
            !(seat == humanSeat && pending?.card == card)) {
          final hand = _state.hands[seat];
          if (hand.isNotEmpty && !hand.contains(card)) {
            // Unknown card of an opponent: it is the one leaving the hand.
            final shown = _state.copy();
            shown.hands[seat][hand.length ~/ 2] = card;
            _state = shown;
          }
          if (_state.hands[seat].contains(card)) {
            if (cap) pending = PendingPlay(seat, card, PastraEngine.preview(_state, card).captured);
            stateVersion++;
            _notify();
            await _wait(cap ? 420 : 40);
            if (_disposed) return;
          }
        }
      }
    }
    await _applyView(next, ev, landingCard, animate);
  }

  int _openingRound = -1;

  Future<void> _guestReveal() async {
    SoundFx.instance.play(Sfx.shuffle, volume: 0.8);
    await _wait(settings.sound ? 1000 : 400);
    final n = _state.table.length;
    for (var i = 1; i <= n; i++) {
      if (_disposed) return;
      tableShown = i;
      SoundFx.instance.play(Sfx.deal);
      _notify();
      if (i == n) _openingSeen = _wait(openingTime);
      await _wait(i == n ? 450 : 330);
    }
    if (_disposed) return;
    tableShown = null;
    _notify();
  }

  Future<void> _applyView(GameState next, Map<String, dynamic>? ev, int? landingCard, bool animate) async {
    if (_disposed) return;
    next = _stabilize(next, _state);
    final lying = List<int>.of(_state.table);
    final wasOver = _state.phase == GamePhase.gameOver;
    final turnChanged = next.current != _state.current ||
        next.cardsInHands != _state.cardsInHands ||
        next.phase != _state.phase;
    _state = next;
    stateVersion++;
    _sent = false;
    _sentTimer?.cancel();
    selected = null;
    pending = null;
    landing = landingCard;
    // Pile game, new round: the opening cards are dealt one by one (like on the host).
    final opening = PastraEngine.isOpeningPosition(_state) && _openingRound != _state.round;
    final reveal = opening && _state.rules.isPile;
    if (opening) _openingRound = _state.round;
    if (opening && !reveal) _openingSeen = _wait(_dealtAtOnce + openingTime);
    tableShown = reveal ? 0 : null;
    final mv = ev?['move'];
    if (mv is Map) {
      final id = (mv['id'] as num).toInt();
      if (lastMove?.id != id) {
        final isCapture = mv['cap'] == true;
        lastMove = LastMove(id, (mv['seat'] as num).toInt(), (mv['card'] as num).toInt(), isCapture);
        SoundFx.instance.play(isCapture ? Sfx.capture : Sfx.play);
      }
    }
    final pa = ev?['pastra'];
    if (pa is Map) {
      final id = (pa['id'] as num).toInt();
      if (pastraEvent?.id != id) {
        final moved = mv is Map ? mv['card'] : null;
        final event = PastraEvent(
          id,
          (pa['seat'] as num).toInt(),
          (pa['pts'] as num).toInt(),
          jack: moved is num && Cards.isJack(moved.toInt()),
        );
        pastraEvent = event;
        // Its cards stay in the middle for it, like on the host (not after a
        // reconnect, when they were not there).
        if (animate && moved is num && lying.isNotEmpty) {
          final play = PendingPlay(event.seat, moved.toInt(), lying);
          final taken = <int>{for (final pile in _state.piles) ...pile};
          if (taken.contains(play.card) && taken.containsAll(lying)) held = play;
        }
        SoundFx.instance.play(event.jack ? Sfx.jackPastra : Sfx.pastra);
        if (settings.haptics) Haptics.big();
        _clearEventLater(event.id);
        // An online guest earns pastra XP like the host does.
        if (isGuest && event.seat == humanSeat) {
          final card = mv is Map ? mv['card'] : null;
          final jack = card is num && Cards.isJack(card.toInt());
          _gamePastras++;
          final xp = Progression.roundXp(pastras: 1, jackPastras: jack ? 1 : 0);
          _gameXp += xp;
          settings.addXp(xp);
          _announce(<String>[
            for (final id in settings.questEvent(QuestEvent(pastras: 1, jackPastras: jack ? 1 : 0)))
              '$questToastPrefix$id',
          ]);
        }
      }
    }
    final qd = ev?['quad'];
    if (qd is Map) {
      final id = (qd['id'] as num).toInt();
      if (quadAlert?.id != id) {
        quadAlert = QuadAlert(id, (qd['seat'] as num).toInt(), <int>[for (final x in qd['cards'] as List) (x as num).toInt()]);
        SoundFx.instance.play(Sfx.pastra);
        if (settings.haptics) Haptics.big();
      }
    } else {
      quadAlert = null;
    }
    final lo = ev?['leftover'];
    leftoverSeat = lo is num ? lo.toInt() : null;
    // After a round: who is ready, and how long the host still waits.
    final ready = ev?['ready'];
    _hostReady = <int>{
      if (ready is List)
        for (final x in ready)
          if (x is num) x.toInt(),
    };
    final left = ev?['readyLeft'];
    readyDeadline = _state.phase == GamePhase.roundOver && left is num
        ? DateTime.now().add(Duration(milliseconds: left.toInt()))
        : null;
    void newTurn() {
      if (_state.phase != GamePhase.playing || !turnChanged) return;
      turnId++;
      if (_state.current == humanSeat) SoundFx.instance.play(Sfx.turn, volume: 0.7);
    }

    // After a pastra the next turn starts when its cards are gone.
    if (held == null) newTurn();
    if (_state.phase == GamePhase.gameOver && !wasOver) {
      SoundFx.instance.play(_state.winner == 0 ? Sfx.win : Sfx.lose);
      _recordGuestGame();
    }
    _notify();
    if (held != null) {
      await _wait(_heldFor);
      if (_disposed) return;
      held = null;
      newTurn();
      _notify();
    }
    if (reveal) await _guestReveal();
    if (landingCard != null) {
      // Non-blocking: the next queued view must not wait for the landing flag.
      Future<void>.delayed(_duration(380), () {
        if (_disposed) return;
        if (landing == landingCard) {
          landing = null;
          _notify();
        }
      });
    }
  }

  /// This finished game for the match history (seen from our side).
  MatchRecord _matchRecord(bool won) {
    final ourTeam = GameState.teamOf(humanSeat);
    return MatchRecord(
      time: DateTime.now().millisecondsSinceEpoch,
      won: won,
      ours: _state.scores[ourTeam],
      theirs: _state.scores[1 - ourTeam],
      mode: tournament ? MatchMode.tournament : (isOnline ? MatchMode.online : MatchMode.offline),
      level: seats[1].level,
      others: <MatchPlayer>[for (var i = 1; i < seats.length; i++) MatchPlayer.of(seats[i])],
      pastras: _gamePastras,
      rounds: _state.round,
    );
  }

  /// An online guest's game counts for the statistics and XP too (the host
  /// does the same for itself). The view is rotated: our team is team 0.
  void _recordGuestGame() {
    if (!isGuest || xpGain != null) return;
    // Over: nothing to come back to.
    settings.rememberRoom(null);
    final won = _state.winner == 0;
    settings.recordGame(won: won, players: _state.numPlayers, level: AiLevel.medium, online: true, pastras: _gamePastras);
    settings.addMatch(_matchRecord(won));
    final amount = Progression.gameXp(won: won, level: AiLevel.medium);
    final lv = settings.addXp(amount);
    _gameXp += amount;
    _payResult(won: won, level: AiLevel.medium);
    xpGain = _gain(lv.after);
    settings.walletChanged();
    onGameFinished?.call(settings);
    final questsDone = settings.questEvent(
      QuestEvent(gameOver: true, won: won, online: true, players: _state.numPlayers),
    );
    _announce(<String>[
      ...settings.unlockAchievements(earnedAchievements(settings.stats)),
      for (final id in questsDone) '$questToastPrefix$id',
    ]);
  }

  @override
  void dispose() {
    _disposed = true;
    _turnTimer?.cancel();
    _warnTimer?.cancel();
    _presenceTimer?.cancel();
    _autoNextTimer?.cancel();
    _sentTimer?.cancel();
    _refusedTimer?.cancel();
    link?.close();
    super.dispose();
  }
}

/// Input of a background bot move (sent to another isolate on mobile).
class _BotTask {
  final GameState state;
  final AiLevel level;
  final int seed;

  const _BotTask(this.state, this.level, this.seed);
}

/// A state sent by the host, waiting to be shown (guest).
class _HostView {
  final GameState state;
  final Map<String, dynamic>? events;

  const _HostView(this.state, this.events);
}
