import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../game/app_settings.dart';
import '../../game/avatar_pic.dart';
import '../../game/economy.dart';
import '../../game/name_filter.dart';
import '../../l10n/online_strings.dart';
import '../../l10n/shop_strings.dart';
import '../../l10n/social_strings.dart';
import '../../l10n/strings.dart';
import '../../online/lobby.dart';
import '../../online/online_service.dart';
import '../../online/room_session.dart';
import '../../online/social_service.dart';
import '../leave_screen.dart';
import '../premium/premium.dart';
import '../table_layout.dart';
import '../theme.dart';
import '../widgets/avatar.dart';
import '../widgets/game_header.dart';
import '../widgets/font_warmup.dart';
import '../widgets/invite_share.dart';
import '../widgets/menu_tiles.dart';
import '../widgets/name_prompt.dart';
import '../widgets/rules_editor.dart';
import '../widgets/wallet_bar.dart';
import 'cup_hub_screen.dart';
import 'friends_screen.dart';
import 'game_screen.dart';
import 'leaderboard_screen.dart';
import 'store_screen.dart';
import 'tables_screen.dart';

/// Create a room or join one with its 4-digit code.
class OnlineScreen extends StatefulWidget {
  const OnlineScreen({super.key, this.joinCode});

  /// Joins this room right away (an invite link or a friend's invitation).
  final String? joinCode;

  @override
  State<OnlineScreen> createState() => _OnlineScreenState();
}

class _OnlineScreenState extends State<OnlineScreen> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _code = TextEditingController();
  bool _checking = true;
  bool _busy = false;
  bool _configured = false;

  /// New rooms are listed in the open tables.
  bool _public = true;
  String? _error;

  /// The room of an online game this player left while it goes on (a bot
  /// plays their seat): the big card offers to go back to it.
  String? _rejoinCode;

  Future<void> _refreshRejoin() async {
    final code = await GuestRoom.stillSeated(SettingsScope.read(context));
    if (mounted && code != _rejoinCode) setState(() => _rejoinCode = code);
  }

  @override
  void initState() {
    super.initState();
    // The quick chat emojis of the games to come: their font now, not mid-game.
    FontWarmup.wantEmojis();
    _name.text = SettingsScope.read(context).playerName;
    _check();
  }

  Future<void> _check() async {
    final problem = await OnlineService.ensureReady();
    if (!mounted) return;
    setState(() {
      _checking = false;
      _configured = problem == null;
    });
    // The player's code ("Player #1270") and online status for friends.
    if (problem == null) {
      unawaited(SocialService.instance.start(SettingsScope.read(context)));
      await _refreshRejoin();
      if (!mounted) return;
    }
    final code = widget.joinCode;
    if (problem == null && code != null) {
      _code.text = code;
      // Somebody new from an invite link: their name first.
      if (SettingsScope.read(context).playerName.isEmpty) {
        final name = await askPlayerName(context);
        if (!mounted) return;
        if (name != null) _name.text = name;
      }
      await _joinCode(code);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _code.dispose();
    super.dispose();
  }

  /// The error text for an online problem (chips and level from the store texts).
  String _errText(AppSettings settings, String code) {
    final shop = ShopStrings(settings.language);
    return switch (code) {
      'chips' => shop.notEnough,
      'level' => shop.levelTooLow,
      _ => OnlineStrings(settings.language).error(code),
    };
  }

  /// The chosen salon, or null (and an error) when the player may not sit there.
  Salon? _salonOrError(AppSettings settings) {
    // Until the store versions: every table is free.
    if (!Economy.enabled) return Economy.salons.first;
    final salon = Economy.salonFor(settings.salonStake);
    if (settings.playerLevel < salon.minLevel) {
      setState(() => _error = _errText(settings, 'level'));
      return null;
    }
    if (settings.chips < salon.stake) {
      setState(() => _error = _errText(settings, 'chips'));
      return null;
    }
    return salon;
  }

  void _openStore() => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const StoreScreen()));

  /// The typed name (saved; the usual one without any), or null and an error
  /// when it is not decent.
  String? _nameOrError(AppSettings settings) {
    final name = _name.text.trim();
    if (!nameAllowed(name)) {
      setState(() => _error = SocialStrings(settings.language).nameNotAllowed);
      return null;
    }
    settings.playerName = name;
    return name.isEmpty ? OnlineStrings(settings.language).defaultName : name;
  }

  Future<void> _create(int players) async {
    final settings = SettingsScope.read(context);
    final t = OnlineStrings(settings.language);
    final name = _nameOrError(settings);
    if (name == null) return;
    final salon = _salonOrError(settings);
    if (salon == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final room = await HostRoom.create(
        settings,
        players: players,
        level: settings.level,
        name: name,
        public: _public,
        stake: salon.stake,
      );
      if (!mounted) {
        room.close();
        return;
      }
      setState(() => _busy = false);
      await Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => LobbyScreen(host: room)),
      );
    } on OnlineException catch (e) {
      if (mounted) setState(() => _error = _errText(settings, e.code));
    } catch (_) {
      if (mounted) setState(() => _error = t.error('network'));
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _join() async {
    final t = OnlineStrings(SettingsScope.read(context).language);
    final code = _code.text.trim();
    if (code.length != 4) {
      setState(() => _error = t.error('notFound'));
      return;
    }
    await _joinCode(code);
  }

  /// Joins the room with this code and opens its waiting room.
  Future<void> _joinCode(String code) async {
    final settings = SettingsScope.read(context);
    final t = OnlineStrings(settings.language);
    final name = _nameOrError(settings);
    if (name == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final room = await GuestRoom.join(code, settings, name);
      if (!mounted) {
        room.close();
        return;
      }
      setState(() => _busy = false);
      await Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => LobbyScreen(guest: room)),
      );
      if (mounted) unawaited(_refreshRejoin());
    } on OnlineException catch (e) {
      if (mounted) setState(() => _error = _errText(settings, e.code));
    } catch (_) {
      if (mounted) setState(() => _error = t.error('network'));
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _openTables() async {
    final code = await Navigator.of(context).push<String>(MaterialPageRoute<String>(builder: (_) => const TablesScreen()));
    if (code == null || !mounted) return;
    await _joinCode(code);
  }

  /// Takes a seat at an open 1v1 table; with none, opens one and waits.
  Future<void> _quickMatch() async {
    final settings = SettingsScope.read(context);
    final t = OnlineStrings(settings.language);
    final name = _nameOrError(settings);
    if (name == null) return;
    final salon = _salonOrError(settings);
    if (salon == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      GuestRoom? guest;
      final tables = Lobby.forQuickMatch(await Lobby.list(), stake: salon.stake);
      for (final table in tables) {
        try {
          guest = await GuestRoom.join(table.code, settings, name);
          break;
        } on OnlineException {
          // Taken or started in the meantime: try the next one.
        }
      }
      if (!mounted) {
        guest?.close();
        return;
      }
      if (guest != null) {
        setState(() => _busy = false);
        await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => LobbyScreen(guest: guest)));
      } else {
        final room = await HostRoom.create(
          settings,
          players: 2,
          level: settings.level,
          name: name,
          public: true,
          autoStart: true,
          stake: salon.stake,
        );
        if (!mounted) {
          room.close();
          return;
        }
        setState(() => _busy = false);
        await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => LobbyScreen(host: room)));
      }
    } on OnlineException catch (e) {
      if (mounted) setState(() => _error = _errText(settings, e.code));
    } catch (_) {
      if (mounted) setState(() => _error = t.error('network'));
    }
    if (mounted) setState(() => _busy = false);
  }

  void _openLeaderboard() =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const LeaderboardScreen()));

  @override
  Widget build(BuildContext context) {
    final settings = SettingsScope.of(context);
    final t = OnlineStrings(settings.language);
    final s = Strings.of(context);
    Widget nameInput({required bool compact}) => TextField(
          controller: _name,
          maxLength: 16,
          style: const TextStyle(color: Colors.white, fontSize: 16),
          decoration: (compact
                  ? InputDecoration(
                      hintText: t.yourName,
                      hintStyle: const TextStyle(color: Colors.white54),
                      counterText: '',
                      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                      filled: true,
                      fillColor: Colors.black.withValues(alpha: 0.25),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Colors.white38),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: PastraColors.gold),
                      ),
                    )
                  : _decoration(t.yourName))
              .copyWith(
            isDense: true,
            prefixIcon: const Icon(Icons.person_outline, color: Colors.white70, size: 20),
            prefixIconConstraints: const BoxConstraints(minWidth: 40, minHeight: 32),
          ),
        );
    final Widget body;
    if (_checking) {
      body = Center(child: Text(t.connecting, style: const TextStyle(color: Colors.white70, fontSize: 18)));
    } else if (!_configured) {
      body = Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420), child: _notConfigured(t)),
        ),
      );
    } else {
      body = LayoutBuilder(
        builder: (context, box) {
          final wide = box.maxWidth >= 640;
          return wide ? _wide(t, s, settings) : _narrow(t, s, settings, nameInput(compact: false));
        },
      );
    }
    final showNameInBar = _configured && !_checking && MediaQuery.sizeOf(context).width >= 640;
    return Scaffold(
      appBar: GameAppBar(
        icon: Icons.public,
        title: Text(t.online, style: const TextStyle(fontWeight: FontWeight.w900)),
        actions: <Widget>[
          IconButton(
            tooltip: SocialStrings(settings.language).friends,
            onPressed: _busy
                ? null
                : () => Navigator.of(context).push(FriendsRoute()),
            icon: ValueListenableBuilder<List<PlayerStatus>>(
              valueListenable: SocialService.instance.requests,
              builder: (context, requests, _) => Badge(
                isLabelVisible: requests.isNotEmpty || settings.friends.any((f) => f.favorite),
                label: requests.isEmpty ? null : Text('${requests.length}'),
                smallSize: 8,
                backgroundColor: PastraColors.gold,
                textColor: Colors.black,
                child: const Icon(Icons.people_alt_rounded),
              ),
            ),
          ),
          if (Economy.enabled)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Center(child: WalletBar(onTap: _openStore, compact: true)),
            ),
          if (showNameInBar)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 16, 6),
              child: Center(child: SizedBox(width: 220, child: nameInput(compact: true))),
            ),
        ],
      ),
      body: Felt(
        child: SafeArea(
          top: false,
          child: Stack(
            children: <Widget>[
              Positioned.fill(child: body),
              if (_busy)
                Positioned.fill(
                  child: ColoredBox(
                    color: Colors.black.withValues(alpha: 0.35),
                    child: const Center(child: CircularProgressIndicator()),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _openCup(OnlineStrings t) {
    final settings = SettingsScope.read(context);
    final name = _nameOrError(settings);
    if (name == null) return;
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => CupHubScreen(name: name)));
  }

  /// The big emerald card: quick match against a player of your level (and
  /// the salon to play in, when chips are on).
  Widget _hero(OnlineStrings t, AppSettings settings, {required bool fill}) {
    final r = BorderRadius.circular(22);
    final rejoin = _rejoinCode;
    final content = rejoin != null
        ? Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: fill ? MainAxisSize.max : MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(t.online, style: PremiumText.eyebrow),
                const SizedBox(height: 6),
                // One line in every language (the card has a fixed height).
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(t.rejoinTitle, style: PremiumText.title.copyWith(fontSize: 30)),
                ),
                const SizedBox(height: 6),
                Text(
                  t.rejoinHint(rejoin),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Color(0xFFBFE3D6), fontSize: 14, fontWeight: FontWeight.w500),
                ),
                if (fill) const Spacer() else const SizedBox(height: 18),
                GoldButton(
                  label: t.rejoin,
                  icon: Icons.login_rounded,
                  onPressed: _busy ? null : () => _joinCode(rejoin),
                ),
              ],
            ),
          )
        : Padding(
      padding: const EdgeInsets.all(22),
      child: Column(
        mainAxisSize: fill ? MainAxisSize.max : MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(t.online, style: PremiumText.eyebrow),
          const SizedBox(height: 6),
          Text(t.quickMatch, style: PremiumText.title.copyWith(fontSize: 30)),
          const SizedBox(height: 6),
          Text(
            t.quickMatchHint,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Color(0xFFBFE3D6), fontSize: 14, fontWeight: FontWeight.w500),
          ),
          if (Economy.enabled) ...<Widget>[
            const SizedBox(height: 14),
            _salonBar(settings),
          ],
          if (fill) const Spacer() else const SizedBox(height: 18),
          GoldButton(
            label: t.quickMatch,
            icon: Icons.bolt_rounded,
            onPressed: _busy ? null : _quickMatch,
          ),
        ],
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: r,
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[Color(0xFF0F6A51), Color(0xFF0A4637), Color(0xFF072C23)],
          stops: <double>[0.0, 0.6, 1.0],
        ),
        border: Border.all(color: PastraColors.gold.withValues(alpha: 0.35)),
        boxShadow: <BoxShadow>[
          BoxShadow(color: Colors.black.withValues(alpha: 0.4), blurRadius: 24, offset: const Offset(0, 10)),
        ],
      ),
      child: ClipRRect(
        borderRadius: r,
        child: Stack(
          children: <Widget>[
            // Two faint gold rings with a "Π" (a table seen from above).
            Positioned(
              right: -80,
              bottom: fill ? 70 : -40,
              child: IgnorePointer(
                child: Container(
                  width: 280,
                  height: 280,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: PastraColors.gold.withValues(alpha: 0.16), width: 2),
                  ),
                  child: Center(
                    child: Container(
                      width: 180,
                      height: 180,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: PastraColors.gold.withValues(alpha: 0.12), width: 2),
                      ),
                      child: Text(
                        'Π',
                        style: TextStyle(
                          fontFamily: 'Manrope',
                          fontSize: 90,
                          fontWeight: FontWeight.w800,
                          height: 1,
                          color: PastraColors.gold.withValues(alpha: 0.12),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (fill) Positioned.fill(child: content) else content,
          ],
        ),
      ),
    );
  }

  /// Cups, open tables and the leaderboard as small tiles (wide screens).
  List<Widget> _moreTiles(OnlineStrings t, {required double height}) => <Widget>[
        LobbyTile(
          icon: Icons.emoji_events_rounded,
          label: t.cup,
          height: height,
          onTap: _busy ? null : () => _openCup(t),
        ),
        LobbyTile(
          icon: Icons.table_restaurant_rounded,
          label: t.openTables,
          height: height,
          onTap: _busy ? null : _openTables,
        ),
        LobbyTile(
          icon: Icons.leaderboard_rounded,
          label: t.leaderboard,
          height: height,
          onTap: _busy ? null : _openLeaderboard,
        ),
      ];

  /// Cups, open tables and the leaderboard: rows like the lobby's.
  List<Widget> _moreRows(OnlineStrings t, {required bool compact}) {
    final h = compact ? 60.0 : 68.0;
    return <Widget>[
      ModeRow(
        icon: Icons.emoji_events_rounded,
        accent: PastraColors.gold,
        title: t.cup,
        subtitle: t.cupHint,
        height: h,
        onTap: _busy ? null : () => _openCup(t),
      ),
      ModeRow(
        icon: Icons.table_restaurant_rounded,
        accent: PastraColors.teal,
        title: t.openTables,
        height: h,
        onTap: _busy ? null : _openTables,
      ),
      ModeRow(
        icon: Icons.leaderboard_rounded,
        accent: PastraColors.coral,
        title: t.leaderboard,
        height: h,
        onTap: _busy ? null : _openLeaderboard,
      ),
    ];
  }

  /// Public (listed in the open tables) or private (code only): a switch in
  /// the title row of "Create a room".
  Widget _visibilityPill(OnlineStrings t) {
    return Tooltip(
      message: t.showInTables,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: _busy ? null : () => setState(() => _public = !_public),
        child: Padding(
          padding: const EdgeInsets.only(left: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(_public ? Icons.public : Icons.lock_outline, size: 18, color: _public ? PastraColors.gold : PastraColors.text2),
              const SizedBox(width: 6),
              Text(
                _public ? t.publicRoom : t.privateRoom,
                style: TextStyle(
                  color: _public ? PastraColors.gold : PastraColors.text2,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              SizedBox(
                height: 30,
                child: FittedBox(
                  child: Switch(
                    value: _public,
                    onChanged: _busy ? null : (v) => setState(() => _public = v),
                    activeThumbColor: PastraColors.gold,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// A room of your own: 1 vs 1 or 2 vs 2, public or private, your rules.
  Widget _createPanel(OnlineStrings t, Strings s, {bool compact = false}) => SectionPanel(
        padding: compact ? _compactPanel : _panel,
        title: t.createRoom,
        icon: Icons.add_rounded,
        trailing: _visibilityPill(t),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: GlassButton(
                    icon: Icons.person_rounded,
                    label: s.mode1v1,
                    height: 48,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    onPressed: _busy ? null : () => _create(2),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: GlassButton(
                    icon: Icons.groups_rounded,
                    label: s.mode2v2,
                    height: 48,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    onPressed: _busy ? null : () => _create(4),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            // The rules of the room's game (the host's choice).
            RulesButton(enabled: !_busy),
          ],
        ),
      );

  static const EdgeInsets _panel = EdgeInsets.fromLTRB(16, 14, 16, 16);

  /// On a phone held sideways.
  static const EdgeInsets _compactPanel = EdgeInsets.fromLTRB(14, 10, 14, 12);

  /// A friend's room: the four-digit code.
  Widget _joinPanel(OnlineStrings t, {bool compact = false, bool expand = false}) => SectionPanel(
        padding: compact ? _compactPanel : _panel,
        expand: expand,
        title: t.joinRoom,
        icon: Icons.vpn_key_rounded,
        accent: PastraColors.teal,
        child: Row(
          children: <Widget>[
            Expanded(
              child: TextField(
                controller: _code,
                keyboardType: TextInputType.number,
                maxLength: 4,
                textAlign: TextAlign.center,
                inputFormatters: <TextInputFormatter>[FilteringTextInputFormatter.digitsOnly],
                style: const TextStyle(color: PastraColors.text, fontSize: 24, letterSpacing: 10, fontWeight: FontWeight.w800),
                // A plain hint (not a label): it must not take the big spaced-out
                // style of the code itself.
                decoration: InputDecoration(
                  hintText: t.codeHint,
                  hintMaxLines: 1,
                  hintStyle: const TextStyle(color: PastraColors.muted, fontSize: 15, letterSpacing: 0, fontWeight: FontWeight.w500),
                  counterText: '',
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
                ),
                onSubmitted: (_) => _busy ? null : _join(),
              ),
            ),
            const SizedBox(width: 10),
            SizedBox(
              width: 116,
              child: GoldButton(
                label: t.join,
                icon: Icons.login_rounded,
                height: 50,
                fontSize: 17,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                onPressed: _busy ? null : _join,
              ),
            ),
          ],
        ),
      );

  Widget? _errorText() => _error == null
      ? null
      : Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            _error!,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(color: PastraColors.coral, fontSize: 15, fontWeight: FontWeight.w600),
          ),
        );

  /// Landscape (phones held sideways, tablets, desktop): the quick match
  /// card on the left; rooms, cups, open tables and the leaderboard on the
  /// right (on a phone the last three lie under the quick match card, so that
  /// everything fits).
  Widget _wide(OnlineStrings t, Strings s, AppSettings settings) {
    final error = _errorText();
    return LayoutBuilder(
      builder: (context, box) {
        final compact = box.maxHeight < 420;
        final gap = compact ? 10.0 : 14.0;
        if (compact) {
          final tiles = _moreTiles(t, height: 46);
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1080),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Expanded(child: _hero(t, settings, fill: true)),
                          SizedBox(height: gap),
                          Row(
                            children: <Widget>[
                              for (final (i, tile) in tiles.indexed) ...<Widget>[
                                if (i > 0) SizedBox(width: gap),
                                Expanded(child: tile),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                    SizedBox(width: gap),
                    // Both columns end on the same line; with an error under
                    // the code field this one scrolls.
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, side) {
                          final fill = error == null && side.maxHeight >= 335;
                          final join = _joinPanel(t, compact: true, expand: fill);
                          final rooms = Column(
                            mainAxisSize: fill ? MainAxisSize.max : MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              _createPanel(t, s, compact: true),
                              SizedBox(height: gap),
                              if (fill) Expanded(child: join) else join,
                              if (error != null) error,
                            ],
                          );
                          return fill ? rooms : SingleChildScrollView(child: rooms);
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }
        // Not taller than this on a big window: the content stays compact
        // in the middle instead of stretching from top to bottom.
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1080, maxHeight: 520),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Expanded(child: _hero(t, settings, fill: true)),
                  SizedBox(width: gap),
                  Expanded(
                    // The tiles take what is left, so both columns end on the
                    // same line; a very low window scrolls instead.
                    child: LayoutBuilder(
                      builder: (context, side) {
                        final fill = side.maxHeight >= 380;
                        final tileRow = Row(
                          crossAxisAlignment: fill ? CrossAxisAlignment.stretch : CrossAxisAlignment.center,
                          children: <Widget>[
                            for (final (i, tile) in _moreTiles(t, height: fill ? double.infinity : 74).indexed) ...<Widget>[
                              if (i > 0) SizedBox(width: gap),
                              Expanded(child: tile),
                            ],
                          ],
                        );
                        final column = Column(
                          mainAxisSize: fill ? MainAxisSize.max : MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            _createPanel(t, s),
                            SizedBox(height: gap),
                            _joinPanel(t),
                            if (error != null) error,
                            SizedBox(height: gap),
                            if (fill) Expanded(child: tileRow) else tileRow,
                          ],
                        );
                        return fill ? column : SingleChildScrollView(child: column);
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// Portrait: everything in one column.
  Widget _narrow(OnlineStrings t, Strings s, AppSettings settings, Widget nameField) {
    final error = _errorText();
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              nameField,
              const SizedBox(height: 10),
              _hero(t, settings, fill: false),
              const SizedBox(height: 14),
              _createPanel(t, s),
              const SizedBox(height: 12),
              _joinPanel(t),
              if (error != null) error,
              for (final r in _moreRows(t, compact: false)) ...<Widget>[const SizedBox(height: 10), r],
            ],
          ),
        ),
      ),
    );
  }

  /// The salons (entry fees) for quick match and new tables, and what the
  /// winner gets in the chosen one.
  Widget _salonBar(AppSettings settings) {
    final shop = ShopStrings(settings.language);
    final chosen = Economy.salonFor(settings.salonStake);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SizedBox(
          height: 62,
          child: Center(
            child: ListView(
              shrinkWrap: true,
              scrollDirection: Axis.horizontal,
              children: <Widget>[
                for (final salon in Economy.salons)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: _SalonChip(
                      salon: salon,
                      shop: shop,
                      selected: salon.stake == chosen.stake,
                      locked: settings.playerLevel < salon.minLevel,
                      short: settings.chips < salon.stake,
                      onTap: _busy
                          ? null
                          : () => setState(() {
                                settings.salonStake = salon.stake;
                                _error = null;
                              }),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 4),
        Tooltip(
          message: shop.salonHint,
          child: Text(
            chosen.free
                ? '${shop.salonName(chosen)} · ${shop.free}'
                : '${shop.entry(Economy.group(chosen.stake))} · ${shop.pot(Economy.group(Economy.payout(chosen.stake)))}',
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Color(0xFFBFE3D6), fontSize: 13, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }

  Widget _notConfigured(OnlineStrings t) => Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const Icon(Icons.cloud_off, size: 48, color: PastraColors.gold),
          const SizedBox(height: 12),
          Text(
            t.notConfigured,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Text(
            t.notConfiguredHint,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white70, fontSize: 14),
          ),
        ],
      );

  InputDecoration _decoration(String label) => InputDecoration(
        labelText: label,
        counterText: '',
        labelStyle: const TextStyle(color: Colors.white70),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Colors.white38),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: PastraColors.gold),
        ),
      );
}

/// Waiting room: shows the code and who has joined.
class LobbyScreen extends StatefulWidget {
  const LobbyScreen({super.key, this.host, this.guest, this.cupOpponent, this.rematch = false})
      : assert((host == null) != (guest == null));

  /// The table of a rematch (after an online game).
  final bool rematch;

  final HostRoom? host;
  final GuestRoom? guest;

  /// A tournament match against this player: no "play against the computer"
  /// (a match with a bot would count as a win).
  final String? cupOpponent;

  @override
  State<LobbyScreen> createState() => _LobbyScreenState();
}

class _LobbyScreenState extends State<LobbyScreen> {
  bool _handedOver = false;
  bool _starting = false;

  RoomWatcher get _watcher => widget.host?.watcher ?? widget.guest!.watcher;

  String get _code => widget.host?.code ?? widget.guest!.code;

  @override
  void initState() {
    super.initState();
    widget.guest?.controller.addListener(_guestGameReady);
    widget.guest?.closed.addListener(_guestClosed);
    final auto = widget.host?.autoStart == true;
    if (auto) widget.host!.watcher.addListener(_autoStart);
    // On a fast connection all of this may have happened before this screen
    // was there to hear of it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _guestGameReady();
      _guestClosed();
      if (auto) _autoStart();
    });
    if (_searching) {
      // (A slow timer: one rebuild a second for the clock.)
      _clock = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted && !_starting) setState(() => _waited++);
      });
    }
    // A tournament match starts at the latest at this time, with bots for
    // whoever did not come.
    final by = widget.host?.startBy;
    if (by != null) {
      final wait = by.difference(DateTime.now());
      _startTimer = Timer(wait.isNegative ? Duration.zero : wait, () {
        if (mounted && !_starting) _start();
      });
    }
  }

  Timer? _startTimer;

  /// The host arranging the seats: the seat of the player picked to move.
  int? _picked;

  void _arrange(int seat) {
    final host = widget.host;
    final from = _picked;
    if (host == null) return;
    if (from == null) {
      setState(() => _picked = seat);
    } else {
      setState(() => _picked = null);
      if (from != seat) host.moveSeat(from, seat);
    }
  }

  /// Quick match: seconds spent searching; after [offerBotAfter] with nobody
  /// the computer is offered as the opponent.
  int _waited = 0;
  Timer? _clock;
  static const int offerBotAfter = 25;

  bool get _searching =>
      widget.host?.autoStart == true && widget.cupOpponent == null && !widget.rematch;

  /// Quick match: the game starts by itself once every seat is taken.
  void _autoStart() {
    final host = widget.host;
    if (host == null || _starting || !mounted) return;
    final info = host.watcher.info;
    if (info.exists && info.joined >= (host.expectedPeople ?? info.players)) _start();
  }

  /// The people at this table go to the recent players (friends list).
  void _rememberPlayers() {
    final me = OnlineService.uid;
    final people = <String, String>{
      for (final seat in _watcher.info.seats)
        if (seat.uid != null && seat.uid != me) seat.uid!: seat.name,
    };
    SettingsScope.read(context).addRecentPlayers(people);
  }

  void _guestGameReady() {
    final c = widget.guest?.controller.value;
    if (c == null || _handedOver || !mounted || isLeaving(context)) return;
    _handedOver = true;
    _rememberPlayers();
    unawaited(replaceScreen(context, MaterialPageRoute<void>(builder: (_) => GameScreen(controller: c))));
  }

  void _guestClosed() {
    if (_handedOver || !mounted || isLeaving(context) || widget.guest?.closed.value != true) return;
    final t = OnlineStrings(SettingsScope.read(context).language);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t.hostLeft)));
    leaveScreen(context);
  }

  Future<void> _start() async {
    final host = widget.host;
    if (host == null || _starting) return;
    setState(() => _starting = true);
    try {
      final c = await host.start();
      if (!mounted || isLeaving(context)) return;
      _handedOver = true;
      _rememberPlayers();
      await replaceScreen(context, MaterialPageRoute<void>(builder: (_) => GameScreen(controller: c)));
    } catch (_) {
      if (mounted) setState(() => _starting = false);
    }
  }

  @override
  void dispose() {
    widget.guest?.controller.removeListener(_guestGameReady);
    widget.guest?.closed.removeListener(_guestClosed);
    widget.host?.watcher.removeListener(_autoStart);
    _startTimer?.cancel();
    _clock?.cancel();
    if (!_handedOver) {
      widget.host?.close();
      widget.guest?.close();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = OnlineStrings(SettingsScope.of(context).language);
    final isHost = widget.host != null;
    final quick = widget.host?.autoStart == true;
    final cup = widget.cupOpponent != null;
    // Nobody came for a while: the computer is offered more clearly.
    final offerBot = _searching && _waited >= offerBotAfter && (widget.host?.watcher.info.joined ?? 0) < 2;
    return Scaffold(
      appBar: GameAppBar(
        icon: Icons.public,
        title: Text(
          cup ? t.cup : (widget.rematch ? SocialStrings(SettingsScope.of(context).language).rematch : (quick ? t.quickMatch : t.online)),
          style: const TextStyle(fontWeight: FontWeight.w900),
        ),
      ),
      body: Felt(
        child: SafeArea(
          top: false,
          child: AnimatedBuilder(
            animation: _watcher,
            builder: (context, _) {
              final info = _watcher.info;
              final codeCard = cup
                  ? _WaitHero(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          const Icon(Icons.emoji_events_rounded, color: PastraColors.gold, size: 48),
                          const SizedBox(height: 6),
                          Text(
                            Strings.of(context).vsName(widget.cupOpponent!),
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: PastraColors.text, fontSize: 24, fontWeight: FontWeight.w800),
                          ),
                        ],
                      ),
                    )
                  : RoomCodeCard(
                      code: _code,
                      showInvite: !quick || widget.rematch,
                      onInviteFriends: isHost && SettingsScope.of(context).friends.isNotEmpty
                          ? () => showInviteFriendsSheet(context, _code)
                          : null,
                    );
              final stake = widget.host?.stake ?? widget.guest!.stake;
              final actions = <Widget>[
                if (stake > 0) ...<Widget>[
                  _StakeBadge(stake: stake, shop: ShopStrings(SettingsScope.of(context).language)),
                  const SizedBox(height: 12),
                ],
                if (isHost && quick) ...<Widget>[
                  SearchStatus(
                    label: cup
                        ? t.cupOpponentWait(widget.cupOpponent!)
                        : (widget.rematch
                            ? SocialStrings(SettingsScope.of(context).language).rematchWait
                            : (offerBot ? t.nobodyYet : t.searching)),
                    seconds: _searching ? _waited : null,
                    offerBot: offerBot,
                    hint: t.nobodyYetHint,
                    botLabel: cup ? null : t.playVsBot,
                    onBot: _starting ? null : _start,
                  ),
                ] else if (isHost) ...<Widget>[
                  if (info.players == 4 && !cup && info.status == 'lobby')
                    SeatArrangeControls(seatChoice: info.seatChoice, onSeatChoice: widget.host!.setSeatChoice),
                  Text(
                    t.botFills,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: PastraColors.text2, fontSize: 13),
                  ),
                  const SizedBox(height: 10),
                  BigButton(icon: Icons.play_arrow_rounded, label: t.start, onPressed: _starting ? null : _start),
                ] else ...<Widget>[
                  if (info.players == 4 && !info.seatChoice && info.status == 'lobby')
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(
                        t.hostSeats,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: PastraColors.text2, fontSize: 13),
                      ),
                    ),
                  Text(
                    t.waitForHost,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700),
                  ),
                ],
              ];
              // 2v2 in the waiting room: the host seats everybody (a tap on a
              // player, then on the new seat), the guests may take a free
              // seat themselves while the host allows it.
              final inLobby = info.status == 'lobby' && !quick && !cup && info.players == 4;
              final arrange = inLobby && widget.host != null;
              final guest = widget.guest;
              final choose = inLobby && guest != null && info.seatChoice;
              final mySeat = guest?.mySeat ?? 0;
              return LobbyLayout(
                codeCard: codeCard,
                table: info.players == 4
                    ? RoomSeatMap(
                        info: info,
                        mySeat: mySeat,
                        picked: arrange ? _picked : null,
                        onTap: arrange ? _arrange : null,
                        onSit: choose ? guest.sitAt : null,
                      )
                    : RoomTable(info: info),
                seats: <Widget>[
                  if (info.players != 4)
                    for (var i = 0; i < info.players; i++) RoomSeatRow(info: info, index: i, mine: mySeat == i),
                ],
                actions: actions,
              );
            },
          ),
        ),
      ),
    );
  }

}

/// A seat's avatar with a dot (online or away), or an hourglass while the
/// seat is free.
class _SeatAvatar extends StatelessWidget {
  const _SeatAvatar({required this.seat, required this.size});

  final RoomSeat seat;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (seat.uid == null) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white24, width: 1.5)),
        child: Icon(Icons.hourglass_empty_rounded, color: PastraColors.muted, size: size * 0.47),
      );
    }
    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        PlayerAvatar(
          name: seat.name,
          size: size,
          pic: AvatarPic.byName(seat.pic),
          frame: avatarFrameByName(seat.frame),
        ),
        Positioned(
          right: -1,
          bottom: -1,
          child: Container(
            width: 13,
            height: 13,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: seat.online ? PastraColors.teal : PastraColors.coral,
              border: Border.all(color: PastraColors.nightMid, width: 2.5),
            ),
          ),
        ),
      ],
    );
  }
}

/// A seat of a 1v1 waiting room: the player (avatar, online dot, name, host /
/// you) or an empty place.
class RoomSeatRow extends StatelessWidget {
  const RoomSeatRow({super.key, required this.info, required this.index, this.mine = false});

  final RoomInfo info;
  final int index;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final t = OnlineStrings(SettingsScope.of(context).language);
    final seat = info.seats.length > index ? info.seats[index] : const RoomSeat();
    final taken = seat.uid != null;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(8, 8, 14, 8),
      decoration: glassDecoration(radius: 14, selected: mine),
      child: Row(
        children: <Widget>[
          _SeatAvatar(seat: seat, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              taken ? seat.name : t.waiting,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: taken ? (mine ? PastraColors.goldLight : PastraColors.text) : PastraColors.muted,
                fontSize: 16,
                fontWeight: taken ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
          for (final tag in <String>[if (index == 0) t.host, if (mine) t.you])
            Container(
              margin: const EdgeInsetsDirectional.only(start: 6),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: PastraColors.gold.withValues(alpha: 0.5)),
              ),
              child: Text(tag, style: const TextStyle(color: PastraColors.goldLight, fontSize: 12, fontWeight: FontWeight.w600)),
            ),
        ],
      ),
    );
  }
}

/// The table of a 2v2 waiting room with everybody round it, on the side where
/// they will sit in the game: the host at the lower edge, their partner
/// across, the other team (teal) at the sides.
class RoomSeatMap extends StatelessWidget {
  const RoomSeatMap({super.key, required this.info, required this.mySeat, this.picked, this.onTap, this.onSit});

  final RoomInfo info;
  final int mySeat;

  /// The host picked the player on this seat to move.
  final int? picked;

  /// The host arranges the seats: a tap picks a player, a second tap their
  /// new seat (the host stays on theirs).
  final ValueChanged<int>? onTap;

  /// The local player may take a free seat ("Sit here").
  final ValueChanged<int>? onSit;

  @override
  Widget build(BuildContext context) {
    // A phone held sideways has less height.
    final low = MediaQuery.sizeOf(context).height < 500;
    final height = low ? 178.0 : 236.0;
    final chip = low ? 44.0 : 54.0;
    return SizedBox(
      height: height,
      child: LayoutBuilder(
        builder: (context, box) {
          final w = box.maxWidth;
          // The side seats leave the middle of the cloth free; the long ones
          // above and below have room for "host · you".
          final side = min(w * 0.38, 180.0);
          final long = min(w * 0.52, 240.0);
          Rect place(int seat) => switch (TableLayout.sideOf(seat, 4)) {
                SeatSide.bottom => Rect.fromLTWH((w - long) / 2, height - chip, long, chip),
                SeatSide.top => Rect.fromLTWH((w - long) / 2, 0, long, chip),
                SeatSide.right => Rect.fromLTWH(w - side, (height - chip) / 2, side, chip),
                SeatSide.left => Rect.fromLTWH(0, (height - chip) / 2, side, chip),
              };
          final cloth = Rect.fromLTRB(side * 0.55, chip * 0.5, w - side * 0.55, height - chip * 0.5);
          return Stack(
            children: <Widget>[
              Positioned.fromRect(rect: cloth, child: _OvalTable(size: cloth.size)),
              for (var i = 0; i < 4; i++)
                Positioned.fromRect(rect: place(i), child: KeyedSubtree(key: ValueKey<String>('seat-$i'), child: _seat(context, i, chip))),
            ],
          );
        },
      ),
    );
  }

  Widget _seat(BuildContext context, int i, double height) {
    final t = OnlineStrings(SettingsScope.of(context).language);
    final seat = info.seats.length > i ? info.seats[i] : const RoomSeat();
    final taken = seat.uid != null;
    final mine = i == mySeat;
    final first = i.isEven;
    final sit = i > 0 && !mine && !taken && onSit != null;
    final moving = picked == i;
    final VoidCallback? tap = sit
        ? () => onSit!(i)
        : (onTap != null && i > 0 && (picked != null || taken) ? () => onTap!(i) : null);
    final team = first ? PastraColors.gold : PastraColors.teal;
    final radius = BorderRadius.circular(height / 2);
    return DecoratedBox(
      // (Opaque: the cloth lies under it.)
      decoration: BoxDecoration(
        color: sit
            ? PastraColors.gold
            : (mine || moving ? Color.lerp(PastraColors.raised, PastraColors.gold, 0.16) : PastraColors.raised),
        borderRadius: radius,
        border: Border.all(
          color: mine || moving ? PastraColors.gold : team.withValues(alpha: 0.5),
          width: moving ? 2.5 : 1.5,
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: radius,
          onTap: tap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 2, 9, 2),
            child: Row(
              children: <Widget>[
                if (sit)
                  SizedBox.square(
                    dimension: height - 14,
                    child: const Icon(Icons.event_seat_rounded, color: PastraColors.goldInk, size: 20),
                  )
                else
                  _SeatAvatar(seat: seat, size: height - 14),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      // (A long name gets a little smaller instead of being cut.)
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          sit ? t.sitHere : (taken ? seat.name : t.freeSeat),
                          maxLines: 1,
                          style: TextStyle(
                            color: sit
                                ? PastraColors.goldInk
                                : (taken ? (mine ? PastraColors.goldLight : PastraColors.text) : PastraColors.muted),
                            fontSize: 14.5,
                            height: 1.15,
                            fontWeight: taken || sit ? FontWeight.w700 : FontWeight.w500,
                          ),
                        ),
                      ),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          moving
                              ? t.movePicked
                              : <String>[t.team(first ? 1 : 2), if (i == 0) t.host, if (mine) t.you].join(' · '),
                          maxLines: 1,
                          style: TextStyle(
                            color: sit ? PastraColors.goldInk : team,
                            fontSize: 12,
                            height: 1.2,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The waiting room on the screen: on a wide one the room code (or the cup
/// match) on the left and the table with its seats and the buttons on the
/// right, two equal columns; the right one always fits (it is scaled down a
/// little on a low window rather than scrolled), so the start button is
/// always there. On a narrow screen everything in one scrolling column.
/// [seats] are the rows under the table; none when the [table] shows who sits
/// where itself (2v2).
class LobbyLayout extends StatelessWidget {
  const LobbyLayout({super.key, required this.codeCard, required this.table, required this.seats, required this.actions});

  final Widget codeCard;
  final Widget table;
  final List<Widget> seats;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final around = seats.isEmpty;
    return LayoutBuilder(
      builder: (context, box) {
        if (box.maxWidth >= 640) {
          // A phone held sideways: closer together, and a smaller drawing.
          final low = box.maxHeight < 420;
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1000, maxHeight: 520),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: low ? 8 : 16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Expanded(child: Center(child: SingleChildScrollView(child: codeCard))),
                    const SizedBox(width: 16),
                    Expanded(
                      child: SectionPanel(
                        expand: true,
                        padding: EdgeInsets.fromLTRB(14, low ? 8 : 12, 14, low ? 8 : 12),
                        child: LayoutBuilder(
                          builder: (context, inner) => Center(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: SizedBox(
                                width: inner.maxWidth,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: <Widget>[
                                    if (low && !around) SizedBox(height: 80, child: FittedBox(child: table)) else table,
                                    SizedBox(height: low || around ? 8 : 14),
                                    ...seats,
                                    const SizedBox(height: 4),
                                    ...actions,
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }
        return Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  codeCard,
                  const SizedBox(height: 16),
                  table,
                  const SizedBox(height: 14),
                  ...seats,
                  const SizedBox(height: 8),
                  ...actions,
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The room code with the ways to bring people (the waiting room's card).
class RoomCodeCard extends StatelessWidget {
  const RoomCodeCard({super.key, required this.code, this.showInvite = true, this.onInviteFriends});

  final String code;
  final bool showInvite;
  final VoidCallback? onInviteFriends;

  @override
  Widget build(BuildContext context) {
    final t = OnlineStrings(SettingsScope.of(context).language);
    return _WaitHero(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(t.roomCode, style: PremiumText.eyebrow),
          GestureDetector(
            onTap: () => Clipboard.setData(ClipboardData(text: code)),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                code,
                style: const TextStyle(
                  fontSize: 64,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 12,
                  color: PastraColors.goldLight,
                ),
              ),
            ),
          ),
          Text(t.shareCode, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFBFE3D6), fontSize: 14)),
          if (showInvite) ...<Widget>[
            const SizedBox(height: 12),
            InviteShareRow(code: code, onInviteFriends: onInviteFriends),
          ],
        ],
      ),
    );
  }
}

/// The host's seat controls of a 2v2 waiting room: how to move players and
/// whether the guests may pick their own seat.
class SeatArrangeControls extends StatelessWidget {
  const SeatArrangeControls({super.key, required this.seatChoice, required this.onSeatChoice});

  final bool seatChoice;
  final ValueChanged<bool> onSeatChoice;

  @override
  Widget build(BuildContext context) {
    final t = OnlineStrings(SettingsScope.of(context).language);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(t.moveHint, textAlign: TextAlign.center, style: const TextStyle(color: PastraColors.text2, fontSize: 12)),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            SizedBox(
              height: 36,
              child: Transform.scale(scale: 0.8, child: Switch(value: seatChoice, onChanged: onSeatChoice)),
            ),
            Flexible(
              child: Text(
                t.seatChoice,
                style: const TextStyle(color: PastraColors.text, fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// The waiting room's emerald card (the room code, or the cup match).
class _WaitHero extends StatelessWidget {
  const _WaitHero({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[Color(0xFF0F6A51), Color(0xFF0A4637), Color(0xFF072C23)],
          stops: <double>[0.0, 0.6, 1.0],
        ),
        border: Border.all(color: PastraColors.gold.withValues(alpha: 0.35)),
      ),
      child: Material(type: MaterialType.transparency, child: child),
    );
  }
}

/// The oval table seen from above: emerald cloth, wood and a gold edge.
class _OvalTable extends StatelessWidget {
  const _OvalTable({required this.size});

  final Size size;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.all(Radius.elliptical(size.width / 2, size.height / 2)),
        gradient: const RadialGradient(
          colors: <Color>[PastraColors.emeraldLight, PastraColors.emerald, PastraColors.emeraldDark],
          stops: <double>[0.0, 0.6, 1.0],
        ),
        border: Border.all(color: PastraColors.wood, width: 5),
        boxShadow: <BoxShadow>[BoxShadow(color: PastraColors.gold.withValues(alpha: 0.9), spreadRadius: 1.5)],
      ),
      child: SizedBox.fromSize(size: size),
    );
  }
}

/// The table of a 1v1 waiting room seen from above, a dot per seat (gold =
/// taken).
class RoomTable extends StatelessWidget {
  const RoomTable({super.key, required this.info});

  final RoomInfo info;

  @override
  Widget build(BuildContext context) {
    const w = 170.0;
    const h = 84.0;
    const spots = <Offset>[Offset(w / 2, h), Offset(w / 2, 0)];
    bool taken(int i) => info.seats.length > i && info.seats[i].uid != null;
    return Center(
      child: SizedBox(
        width: w + 28,
        height: h + 28,
        child: Stack(
          children: <Widget>[
            const Positioned(left: 14, top: 14, child: _OvalTable(size: Size(w, h))),
            for (var i = 0; i < spots.length; i++)
              Positioned(
                left: spots[i].dx + 14 - 12,
                top: spots[i].dy + 14 - 12,
                child: Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: taken(i) ? PastraColors.gold : PastraColors.raised,
                    border: Border.all(color: taken(i) ? PastraColors.goldLight : Colors.white24, width: 2),
                  ),
                  child: taken(i) ? const Icon(Icons.person_rounded, size: 14, color: PastraColors.goldInk) : null,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// One salon: its name and entry fee; locked below its level.
class _SalonChip extends StatelessWidget {
  const _SalonChip({
    required this.salon,
    required this.shop,
    required this.selected,
    required this.locked,
    required this.short,
    required this.onTap,
  });

  final Salon salon;
  final ShopStrings shop;
  final bool selected;

  /// The player's level is too low.
  final bool locked;

  /// Not enough chips (still selectable; the store gives more).
  final bool short;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final vip = salon.id == 'vip';
    return Opacity(
      opacity: locked ? 0.5 : (short ? 0.75 : 1),
      child: Material(
        color: selected ? PastraColors.gold.withValues(alpha: 0.22) : Colors.black.withValues(alpha: 0.28),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: locked ? null : onTap,
          child: Container(
            width: 112,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected ? PastraColors.gold : (vip ? diamondColor.withValues(alpha: 0.7) : Colors.white24),
                width: selected ? 2 : 1,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    shop.salonName(salon),
                    style: TextStyle(
                      color: selected ? PastraColors.gold : Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                const SizedBox(height: 3),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: locked
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            const Icon(Icons.lock_rounded, size: 14, color: Colors.white70),
                            const SizedBox(width: 3),
                            Text(shop.fromLevel(salon.minLevel), style: const TextStyle(color: Colors.white70, fontSize: 12)),
                          ],
                        )
                      : salon.free
                          ? Text(shop.free, style: const TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w700))
                          : Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                const ChipIcon(size: 14),
                                const SizedBox(width: 4),
                                Text(
                                  Economy.short(salon.stake),
                                  style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w800),
                                ),
                              ],
                            ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The entry fee and the prize of the table (waiting room).
class _StakeBadge extends StatelessWidget {
  const _StakeBadge({required this.stake, required this.shop});

  final int stake;
  final ShopStrings shop;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.3),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: PastraColors.gold.withValues(alpha: 0.6)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const ChipIcon(size: 20),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                '${shop.salonName(Economy.salonFor(stake))} · ${shop.entry(Economy.group(stake))} · ${shop.pot(Economy.group(Economy.payout(stake)))}',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Quick match waiting: what is happening (with the time spent searching)
/// and the way to play the computer instead – after a while without anybody
/// a gold button with a hint, before that a quiet outline button.
class SearchStatus extends StatelessWidget {
  const SearchStatus({
    super.key,
    required this.label,
    required this.hint,
    this.seconds,
    this.offerBot = false,
    this.botLabel,
    this.onBot,
  });

  final String label;
  final String hint;
  final int? seconds;
  final bool offerBot;

  /// Null: no computer to play against (a tournament match).
  final String? botLabel;
  final VoidCallback? onBot;

  @override
  Widget build(BuildContext context) {
    final secs = seconds;
    final bot = botLabel;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            // The spinner stops once the computer is offered.
            if (offerBot)
              const Icon(Icons.hourglass_bottom_rounded, color: PastraColors.gold, size: 22)
            else
              const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.5, color: PastraColors.gold),
              ),
            const SizedBox(width: 12),
            Flexible(
              child: Text(
                label,
                style: const TextStyle(color: PastraColors.text, fontSize: 17, fontWeight: FontWeight.w700),
              ),
            ),
            if (secs != null) ...<Widget>[
              const SizedBox(width: 10),
              Text(
                '${secs ~/ 60}:${(secs % 60).toString().padLeft(2, '0')}',
                style: const TextStyle(
                  color: PastraColors.text2,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
                ),
              ),
            ],
          ],
        ),
        if (bot != null && offerBot) ...<Widget>[
          const SizedBox(height: 8),
          Text(hint, textAlign: TextAlign.center, style: const TextStyle(color: PastraColors.text2, fontSize: 13)),
          const SizedBox(height: 12),
          GoldButton(icon: Icons.smart_toy_rounded, label: bot, onPressed: onBot),
        ] else if (bot != null) ...<Widget>[
          const SizedBox(height: 12),
          BigOutlineButton(icon: Icons.smart_toy_outlined, label: bot, onPressed: onBot),
        ],
      ],
    );
  }
}
