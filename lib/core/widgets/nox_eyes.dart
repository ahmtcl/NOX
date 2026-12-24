import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/nox_theme.dart';

/// "göz", or only its "ö", whose dots are eyes. They look around and blink
/// once when the widget appears, then stay calm.
class NoxEyes extends StatefulWidget {
  const NoxEyes(
      {super.key,
      this.before = '',
      this.after = '',
      this.color = NoxPalette.ground,
      this.animate = true,
      this.semanticsLabel});
  final String before, after;
  final Color color;
  final bool animate;
  final String? semanticsLabel;

  @override
  State<NoxEyes> createState() => _NoxEyesState();
}

class _NoxEyesState extends State<NoxEyes> with SingleTickerProviderStateMixin {
  late final _look = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 4200));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!widget.animate || MediaQuery.disableAnimationsOf(context)) {
      _look.value = 1;
    } else if (_look.value == 0) {
      _look.forward();
    }
  }

  @override
  void dispose() {
    _look.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
      label: widget.semanticsLabel,
      image: widget.semanticsLabel != null,
      child: CustomPaint(
          size: Size.infinite,
          painter:
              _EyesPainter(widget.before, widget.after, widget.color, _look)));
}

class _EyesPainter extends CustomPainter {
  _EyesPainter(this.before, this.after, this.color, this.look)
      : super(repaint: look);
  final String before, after;
  final Color color;
  final Animation<double> look;

  static const _width = 92.0;

  static TextPainter _text(String text, double size, Color color) =>
      TextPainter(
          text: TextSpan(
              text: text,
              style:
                  NoxType.style(900, width: _width, size: size, color: color)),
          textDirection: TextDirection.ltr,
          textScaler: TextScaler.noScaling,
          maxLines: 1)
        ..layout();

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final probe = [before, 'o', after].map((t) => _text(t, 100, color));
    final wide = probe.fold(0.0, (sum, t) => sum + t.width);
    // Eyes above the o, the o itself and room below for a g.
    const rise = 1.06;
    final drop = before.isEmpty && after.isEmpty ? .02 : .24;
    final em = math.min(size.width / wide * 100, size.height / (rise + drop));
    final parts = [before, 'o', after].map((t) => _text(t, em, color)).toList();
    final total = parts.fold(0.0, (sum, t) => sum + t.width);
    final baseline = (size.height + (rise - drop) * em) / 2;
    var x = before.isEmpty ? (size.width - total) / 2 : 0.0;
    var center = 0.0;
    for (final (index, part) in parts.indexed) {
      final base =
          part.computeDistanceToActualBaseline(TextBaseline.alphabetic);
      part.paint(canvas, Offset(x, baseline - base));
      if (index == 1) center = x + part.width / 2;
      x += part.width;
      part.dispose();
    }
    final radius = em * .115;
    final y = baseline - em * .56 - radius * 1.12;
    final t = look.value;
    double between(double from, double to) =>
        Curves.easeInOut.transform(((t - from) / (to - from)).clamp(0.0, 1.0));
    final side = -between(.12, .2) + 2 * between(.42, .5) - between(.8, .88);
    final open =
        1 - math.sin(math.pi * ((t - .62) / .08).clamp(0.0, 1.0)) * .94;
    for (final direction in const [-1, 1]) {
      canvas
        ..save()
        ..translate(center + direction * radius * 1.2, y)
        ..scale(1, open)
        ..drawCircle(Offset.zero, radius, Paint()..color = Colors.white)
        ..drawCircle(Offset(side * radius * .36, radius * .08), radius * .47,
            Paint()..color = NoxPalette.ground)
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_EyesPainter old) =>
      old.before != before || old.after != after || old.color != color;
}
