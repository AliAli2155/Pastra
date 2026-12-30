import 'package:flutter/widgets.dart';

/// Whether the screen of [context] is on its way out: the player went back, and
/// it is only still there for the end of its animation. (`mounted` is true
/// until then.)
bool isLeaving(BuildContext context) => !(ModalRoute.of(context)?.isActive ?? true);

/// Closes the screen of [context] from the program (its table is gone), with
/// the windows open over it. Nothing happens when the player is leaving it
/// already: another pop would take away the screen before it, and the last one
/// leaves nothing but black.
void leaveScreen(BuildContext context) {
  final route = ModalRoute.of(context);
  if (route == null || !route.isActive) return;
  Navigator.of(context)
    ..popUntil((r) => r == route)
    ..pop();
}

/// Puts [next] in the place of the screen of [context] (the game begins), also
/// when a window is open over it.
Future<void> replaceScreen(BuildContext context, Route<void> next) async {
  final route = ModalRoute.of(context);
  final navigator = Navigator.of(context);
  if (route != null) navigator.popUntil((r) => r == route);
  await navigator.pushReplacement(next);
}
