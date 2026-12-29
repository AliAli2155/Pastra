import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Web: the keyboard of a phone lies over the game, and the browser does not
/// make the game smaller for it. While it is there the whole game moves up
/// just as far as the field one types in needs to be seen.
class KeyboardShift extends StatefulWidget {
  const KeyboardShift({super.key, required this.keyboard, required this.child});

  /// How much of the game's height the keyboard covers (0 = no keyboard).
  final ValueListenable<double> keyboard;
  final Widget child;

  @override
  State<KeyboardShift> createState() => _KeyboardShiftState();
}

class _KeyboardShiftState extends State<KeyboardShift> {
  final GlobalKey _game = GlobalKey();
  double _up = 0;

  /// The frame of a field around its text, and a little air.
  static const double _around = 18;

  @override
  void initState() {
    super.initState();
    widget.keyboard.addListener(_look);
    FocusManager.instance.addListener(_look);
  }

  @override
  void dispose() {
    widget.keyboard.removeListener(_look);
    FocusManager.instance.removeListener(_look);
    super.dispose();
  }

  void _look() {
    if (widget.keyboard.value == 0 && _up == 0) return;
    // Once the field is laid out (a window that has just opened).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final up = _needed();
      if (up != _up) setState(() => _up = up);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  double _needed() {
    final keyboard = widget.keyboard.value;
    final field = FocusManager.instance.primaryFocus?.context;
    if (keyboard == 0 || field == null || !field.mounted) return 0;
    if (field.widget is! EditableText && field.findAncestorWidgetOfExactType<EditableText>() == null) return 0;
    final text = field.findRenderObject();
    final game = _game.currentContext?.findRenderObject();
    if (text is! RenderBox || game is! RenderBox || !text.hasSize) return 0;
    final top = text.localToGlobal(Offset.zero, ancestor: game).dy;
    final below = top + text.size.height + _around - (game.size.height - keyboard);
    // Never so far that its upper edge is gone.
    return below.clamp(0, max(0, top - _around)).toDouble();
  }

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween<double>(end: _up),
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOut,
        builder: (context, up, child) => Transform.translate(offset: Offset(0, -up), child: child),
        child: KeyedSubtree(key: _game, child: widget.child),
      );
}
