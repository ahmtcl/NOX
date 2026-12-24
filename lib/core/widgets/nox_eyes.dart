import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/nox_theme.dart';

/// "göz", or only its "ö", whose dots are eyes. They look around and blink
/// once when the widget appears, then stay calm. [NoxEyes.wordmark] is the
/// name itself: "NOX" with one big eye for its O.
class NoxEyes extends StatefulWidget {
  const NoxEyes(
      {super.key,
      this.before = '',
      this.after = '',
      this.color = NoxPalette.ground,
      this.animate = true,
      this.semanticsLabel})
      : wordmark = false;
  const NoxEyes.wordmark(
      {super.key,
      this.color = NoxPalette.ground,
      this.animate = true,
      this.semanticsLabel})
      : wordmark = true,
        before = 'N',
        after = 'X';
  final bool wordmark;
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
          painter: widget.wordmark
              ? _WordmarkPainter(widget.color, _look)
              : _EyesPainter(
                  widget.before, widget.after, widget.color, _look)));
}

/// Where the pupils look (-1 to 1) and how far the lids are open.
(double side, double open) _glance(double t) {
  double between(double from, double to) =>
      Curves.easeInOut.transform(((t - from) / (to - from)).clamp(0.0, 1.0));
  return (
    -between(.12, .2) + 2 * between(.42, .5) - between(.8, .88),
    1 - math.sin(math.pi * ((t - .62) / .08).clamp(0.0, 1.0)) * .94
  );
}

class _WordmarkPainter extends CustomPainter {
  _WordmarkPainter(this.color, this.look) : super(repaint: look);
  final Color color;
  final Animation<double> look;

  /// Cap height, eye size and gaps as parts of the font size.
  static const _cap = .686, _eye = .80, _gap = .015;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    double width(String t) {
      final p = _EyesPainter._text(t, 100, color);
      final w = p.width / 100;
      p.dispose();
      return w;
    }

    final n = width('N'), x = width('X');
    final wide = n + x + _eye + _gap * 2;
    final em = math.min(size.width / wide, size.height / _eye);
    final left = (size.width - wide * em) / 2;
    final baseline = (size.height + _cap * em) / 2;
    void letter(String t, double at) {
      final p = _EyesPainter._text(t, em, color);
      p.paint(
          canvas,
          Offset(
              at,
              baseline -
                  p.computeDistanceToActualBaseline(TextBaseline.alphabetic)));
      p.dispose();
    }

    letter('N', left);
    letter('X', left + (n + _gap * 2 + _eye) * em);
    final (side, open) = _glance(look.value);
    final radius = _eye * em / 2;
    canvas
      ..translate(left + (n + _gap) * em + radius, size.height / 2)
      ..drawCircle(Offset.zero, radius, Paint()..color = color)
      ..scale(1, open)
      ..drawCircle(Offset.zero, radius * .70, Paint()..color = Colors.white)
      ..drawCircle(Offset(side * radius * .28, radius * .04), radius * .36,
          Paint()..color = NoxPalette.ground);
  }

  @override
  bool shouldRepaint(_WordmarkPainter old) => old.color != color;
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
    final (side, open) = _glance(look.value);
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
