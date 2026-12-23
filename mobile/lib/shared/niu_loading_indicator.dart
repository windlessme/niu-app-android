import 'dart:math';

import 'package:flutter/material.dart';
import 'niu_colors.dart';
import 'niu_motion.dart';

/// Material 3 Expressive's loading mark: a solid shape that turns while it
/// morphs between a few soft polygons. A plain spinner when the phone is set
/// to remove animations.
class NiuLoadingIndicator extends StatefulWidget {
  const NiuLoadingIndicator({super.key, this.size = 40});
  final double size;
  @override
  State<NiuLoadingIndicator> createState() => _NiuLoadingIndicatorState();
}

class _NiuLoadingIndicatorState extends State<NiuLoadingIndicator>
    with SingleTickerProviderStateMixin {
  late final _turn = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3250),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    MediaQuery.disableAnimationsOf(context) ? _turn.stop() : _turn.repeat();
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: widget.size,
    child: MediaQuery.disableAnimationsOf(context)
        ? const CircularProgressIndicator(strokeWidth: 3)
        : RepaintBoundary(
            child: CustomPaint(
              painter: _MorphPainter(_turn, NiuColors.of(context).accent),
            ),
          ),
  );
}

class _MorphPainter extends CustomPainter {
  _MorphPainter(this.turn, this.color) : super(repaint: turn);
  final Animation<double> turn;
  final Color color;

  /// Corners and how far they stand out, one after another.
  static const _shapes = [(9, .07), (5, .11), (4, .12), (7, .09), (3, .13)];

  @override
  void paint(Canvas canvas, Size size) {
    final at = turn.value * _shapes.length;
    final index = at.floor() % _shapes.length;
    // The change happens early in each step, then the shape rests.
    final t = NiuMotion.spring.transform(((at - at.floor()) / .6).clamp(0, 1));
    final (fromCorners, fromDepth) = _shapes[index];
    final (toCorners, toDepth) = _shapes[(index + 1) % _shapes.length];
    final base = size.shortestSide / 2 * .86;
    final spin = 2 * pi * turn.value;
    final path = Path();
    const steps = 120;
    for (var i = 0; i < steps; i++) {
      final angle = 2 * pi * i / steps;
      final radius =
          base *
          (1 +
              fromDepth * (1 - t) * cos(fromCorners * angle) +
              toDepth * t * cos(toCorners * angle));
      final x = size.width / 2 + radius * cos(angle + spin);
      final y = size.height / 2 + radius * sin(angle + spin);
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    canvas.drawPath(path..close(), Paint()..color = color);
  }

  @override
  bool shouldRepaint(_MorphPainter old) => old.color != color;
}
