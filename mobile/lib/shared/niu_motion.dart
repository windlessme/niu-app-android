import 'package:flutter/widgets.dart';

abstract final class NiuMotion {
  static const fast = Duration(milliseconds: 250);
  static const standard = Duration(milliseconds: 350);
  static const slow = Duration(milliseconds: 500);
  static const curve = Curves.easeOut;

  /// Moves and shape changes settle with a slight overshoot, like a spring
  /// (Material 3 Expressive's fast spatial curve). Colours use [curve].
  static const spring = Cubic(.42, 1.67, .21, .9);
  static Duration duration(BuildContext context, [Duration value = fast]) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : value;
}
