import 'package:flutter/widgets.dart';

// Phones and computers: Flutter knows the safe area itself (see
// safe_area_web.dart for the web version).
EdgeInsets webSafeArea() => EdgeInsets.zero;

/// (Web only: elsewhere Flutter makes room for the keyboard itself.)
final ValueNotifier<double> webKeyboard = ValueNotifier<double>(0);
