import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/palette.dart';

/// Barras animadas decorativas. No leen el audio real (eso exigiría permiso
/// de micrófono): se ven igual y gastan mucho menos batería.
/// Un solo controlador y un solo CustomPainter para todas las barras.
class Visualizer extends StatefulWidget {
  const Visualizer({super.key, required this.playing, this.bars = 28, this.height = 40, this.barWidth = 5, this.gap = 4});

  final bool playing;
  final int bars;
  final double height;
  final double barWidth;
  final double gap;

  @override
  State<Visualizer> createState() => _VisualizerState();
}

class _VisualizerState extends State<Visualizer> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1000));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(covariant Visualizer oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    final reduce = MediaQuery.disableAnimationsOf(context);
    if (widget.playing && !reduce) {
      if (!_c.isAnimating) _c.repeat();
    } else {
      _c.stop();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    final w = widget.bars * widget.barWidth + (widget.bars - 1) * widget.gap;
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: SizedBox(
          width: w,
          height: widget.height,
          child: CustomPaint(
            painter: _BarsPainter(
              animation: _c,
              bars: widget.bars,
              barWidth: widget.barWidth,
              gap: widget.gap,
              color: c.accent,
              alt: const Color(0xFF8B7CFF),
              still: !widget.playing,
            ),
          ),
        ),
      ),
    );
  }
}

class _BarsPainter extends CustomPainter {
  _BarsPainter({
    required this.animation,
    required this.bars,
    required this.barWidth,
    required this.gap,
    required this.color,
    required this.alt,
    required this.still,
  }) : super(repaint: animation);

  final Animation<double> animation;
  final int bars;
  final double barWidth;
  final double gap;
  final Color color;
  final Color alt;
  final bool still;

  static const _peaks = [14, 22, 30, 38, 26, 34, 40, 28, 18, 32, 40, 24, 36, 30, 20, 38, 28, 34, 16, 30, 40, 26, 22, 36, 18, 28, 14, 24];

  @override
  void paint(Canvas canvas, Size size) {
    final p1 = Paint()..color = color;
    final p2 = Paint()..color = alt;
    final t = animation.value * 2 * math.pi;
    for (var i = 0; i < bars; i++) {
      final peak = _peaks[i % _peaks.length] / 40 * size.height;
      final k = still ? 0.3 : 0.25 + 0.75 * (0.5 + 0.5 * math.sin(t + i * 0.8));
      final h = math.max(3.0, peak * k);
      final x = i * (barWidth + gap);
      final r = RRect.fromRectAndRadius(Rect.fromLTWH(x, size.height - h, barWidth, h), Radius.circular(barWidth / 2));
      canvas.drawRRect(r, i % 5 == 2 ? p2 : p1);
    }
  }

  @override
  bool shouldRepaint(covariant _BarsPainter old) =>
      old.color != color || old.still != still || old.bars != bars;
}

/// Indicador pequeño de "sonando" para las filas de la lista.
class PlayingBars extends StatelessWidget {
  const PlayingBars({super.key, required this.playing});
  final bool playing;

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Sonando',
        child: Visualizer(playing: playing, bars: 4, height: 18, barWidth: 3, gap: 3),
      );
}
