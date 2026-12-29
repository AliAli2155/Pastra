import 'package:flutter/material.dart';

import '../../game/app_settings.dart';
import '../../game/avatar_pic.dart';
import '../../l10n/social_strings.dart';
import '../../online/social_service.dart';
import '../theme.dart';
import 'avatar.dart';

/// A screen that lists the friend requests itself: no banner over it.
mixin ShowsFriendRequests<T> on Route<T> {}

/// Tells the banner when to wait: while a window (a dialog, a sheet) is open,
/// whose title it would cover, and over a screen with [ShowsFriendRequests].
class FriendRequestQuiet extends NavigatorObserver with ChangeNotifier {
  FriendRequestQuiet._();

  static final FriendRequestQuiet instance = FriendRequestQuiet._();

  final Set<Route<dynamic>> _routes = <Route<dynamic>>{};

  bool get now => _routes.any((r) => r.isActive);

  void _add(Route<dynamic>? route) {
    if (route is! PopupRoute && route is! ShowsFriendRequests) return;
    // (Routes whose navigator is gone are never popped.)
    _routes
      ..removeWhere((r) => !r.isActive)
      ..add(route!);
    notifyListeners();
  }

  void _remove(Route<dynamic>? route) {
    if (_routes.remove(route)) notifyListeners();
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => _add(route);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => _remove(route);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => _remove(route);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    _remove(oldRoute);
    _add(newRoute);
  }
}

/// A friend request (somebody added this player by code), over every
/// screen: accept or decline it right there. Not a game invitation: it only
/// puts the two players in each other's friends list.
class FriendRequestBanner extends StatefulWidget {
  const FriendRequestBanner({super.key});

  @override
  State<FriendRequestBanner> createState() => _FriendRequestBannerState();
}

class _FriendRequestBannerState extends State<FriendRequestBanner> {
  /// Requests closed with ✕ in this session (they stay in the friends
  /// screen).
  final Set<String> _later = <String>{};

  @override
  Widget build(BuildContext context) {
    final quiet = FriendRequestQuiet.instance;
    final requests = SocialService.instance.requests;
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[requests, quiet]),
      builder: (context, _) {
        final waiting = requests.value.where((r) => !_later.contains(r.uid)).toList();
        if (waiting.isEmpty || quiet.now) return const SizedBox.shrink();
        final r = waiting.first;
        final settings = SettingsScope.of(context);
        final t = SocialStrings(settings.language);
        // On a phone held sideways no lower than the app bar (46).
        final low = MediaQuery.sizeOf(context).height < 460;
        return SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 8, vertical: low ? 1 : 8),
              child: TweenAnimationBuilder<double>(
                key: ValueKey<String>(r.uid),
                tween: Tween<double>(begin: 0, end: 1),
                duration: const Duration(milliseconds: 400),
                curve: Curves.easeOutBack,
                builder: (context, v, child) => Transform.translate(offset: Offset(0, -90 * (1 - v)), child: child),
                child: Material(
                  type: MaterialType.transparency,
                  child: Container(
                    key: const ValueKey<String>('friend-request'),
                    constraints: const BoxConstraints(maxWidth: 520),
                    padding: EdgeInsets.fromLTRB(10, low ? 3 : 10, 6, low ? 3 : 10),
                    decoration: BoxDecoration(
                      color: const Color(0xF2181B20),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: PastraColors.teal.withValues(alpha: 0.8), width: 1.5),
                      boxShadow: <BoxShadow>[BoxShadow(color: Colors.black.withValues(alpha: 0.5), blurRadius: 16)],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        PlayerAvatar(
                          name: r.name,
                          size: low ? 32 : 42,
                          pic: AvatarPic.byName(r.pic),
                          frame: avatarFrameByName(r.frame),
                        ),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                t.friendRequests,
                                style: TextStyle(color: PastraColors.teal, fontSize: low ? 11 : 12, height: low ? 1.1 : null, fontWeight: FontWeight.w700),
                              ),
                              Text.rich(
                                TextSpan(
                                  children: <InlineSpan>[
                                    TextSpan(text: r.name),
                                    if (r.tag.isNotEmpty) TextSpan(text: ' #${r.tag}', style: const TextStyle(color: PastraColors.gold)),
                                  ],
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: PastraColors.text, fontSize: 15, fontWeight: FontWeight.w700),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        TextButton(
                          style: low
                              ? TextButton.styleFrom(
                                  minimumSize: const Size(48, 36),
                                  padding: const EdgeInsets.symmetric(horizontal: 10),
                                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                )
                              : null,
                          onPressed: () => SocialService.instance.declineRequest(r),
                          child: Text(t.decline, style: const TextStyle(color: PastraColors.text2, fontWeight: FontWeight.w700)),
                        ),
                        const SizedBox(width: 4),
                        FilledButton(
                          style: low
                              ? FilledButton.styleFrom(
                                  minimumSize: const Size(64, 36),
                                  padding: const EdgeInsets.symmetric(horizontal: 16),
                                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                  textStyle: const TextStyle(
                                    fontFamily: appFont,
                                    fontFamilyFallback: appFontFallback,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                  ),
                                )
                              : null,
                          onPressed: () => SocialService.instance.acceptRequest(settings, r),
                          child: Text(t.accept),
                        ),
                        IconButton(
                          style: low ? IconButton.styleFrom(tapTargetSize: MaterialTapTargetSize.shrinkWrap) : null,
                          padding: low ? EdgeInsets.zero : null,
                          constraints: low ? const BoxConstraints.tightFor(width: 36, height: 36) : null,
                          onPressed: () => setState(() => _later.add(r.uid)),
                          // (No tooltip: over the screens there is no overlay to show it in.)
                          icon: Icon(
                            Icons.close_rounded,
                            color: PastraColors.muted,
                            size: 20,
                            semanticLabel: MaterialLocalizations.of(context).closeButtonTooltip,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
