import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/nox_theme.dart';

/// One set line: text, Archivo width, size and position of its baseline.
class NoxPosterLine {
  const NoxPosterLine(this.text, this.width, this.size, this.x, this.baseline);
  final String text;
  final double width, size, x, baseline;
}

/// Sets a sentence so that its lines fill a box from edge to edge. Archivo's
/// width axis is what lets a short word stand tall and a long one stay flat.
class NoxPosterLayout {
  const NoxPosterLayout._(this.lines, this.height);
  final List<NoxPosterLine> lines;
  final double height;

  static const _widths = [62.0, 75.0, 87.0, 100.0, 112.0, 125.0];
  static const _step = 4.0;
  static final _cache = <(String, int, int), NoxPosterLayout>{};
  static final _advances = <(String, double), double>{};

  static NoxPosterLayout of(String text, Size box) {
    final key = (text, box.width.round(), box.height.round());
    final known = _cache[key];
    if (known != null) return known;
    if (_cache.length > 60) _cache.clear();
    if (_advances.length > 2000) _advances.clear();
    return _cache[key] = _solve(text, box);
  }

  /// Advance of a word at size 1.
  static double _advance(String word, double width) =>
      _advances.putIfAbsent((word, width), () {
        final painter = _painter(word, width, 100, Colors.black);
        final advance = painter.width / 100;
        painter.dispose();
        return advance;
      });

  // Ink above and below the baseline, in em, by kind of letter.
  static double _rise(String line) {
    var rise = .55;
    for (final char in line.characters) {
      if ('ĞİÖÜÂÎÛ'.contains(char)) return .89;
      if (!'acçemnopqrsşuvwxyzıg.,-… '.contains(char)) rise = .74;
    }
    return rise;
  }

  static double _drop(String line) =>
      line.characters.any('çgğjpqyşÇŞQ,;'.contains) ? .22 : .02;

  static double _bearing(String line) => switch (line.characters.first) {
        'v' || 'w' || 'x' || 'y' || 'f' || 'A' || 'V' || 'W' || 'Y' || 'T' => 0,
        'b' ||
        'p' ||
        'B' ||
        'D' ||
        'E' ||
        'F' ||
        'H' ||
        'K' ||
        'L' ||
        'M' ||
        'N' ||
        'P' ||
        'R' ||
        'I' ||
        'İ' =>
          .055,
        'h' ||
        'i' ||
        'ı' ||
        'k' ||
        'l' ||
        'm' ||
        'n' ||
        'r' ||
        'u' ||
        'ü' =>
          .04,
        _ => .025,
      };

  static NoxPosterLayout _solve(String text, Size box) {
    final words =
        text.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (words.isEmpty || box.isEmpty) return const NoxPosterLayout._([], 0);
    final longest = words.map((w) => w.characters.length).reduce(math.max);
    final total = words.join(' ').characters.length;
    NoxPosterLayout? best;
    var bestScore = double.infinity;
    final seen = <int>{};
    for (var limit = longest; limit <= math.max(total, longest); limit++) {
      final lines = <String>[];
      for (final word in words) {
        if (lines.isNotEmpty &&
            lines.last.characters.length + 1 + word.characters.length <=
                limit) {
          lines.last = '${lines.last} $word';
        } else {
          lines.add(word);
        }
      }
      if (!seen.add(lines.length) || lines.length > 12) continue;
      final (score, layout) = _fill(lines, box);
      if (score < bestScore) {
        bestScore = score;
        best = layout;
      }
    }
    return best ?? const NoxPosterLayout._([], 0);
  }

  /// Picks a width for every line so the stack gets as close as possible to
  /// the height of the box without leaving it.
  static (double, NoxPosterLayout) _fill(List<String> lines, Size box) {
    final gap = math.max(4.0, box.width * .025);
    final sizes = [
      for (final line in lines)
        [
          for (final width in _widths)
            math.min(
                box.width * .99 / _lineAdvance(line, width),
                // A one-letter line would otherwise swallow the page.
                box.height *
                    (lines.length == 1 ? 1 : .52) /
                    (_rise(line) + _drop(line)))
        ]
    ];
    double tall(int line, int width) =>
        sizes[line][width] * (_rise(lines[line]) + _drop(lines[line])) +
        (line == 0 ? 0 : gap);
    final room = (box.height / _step).floor();
    // state: (height, width index) -> (cost, path)
    var states = <(int, int), (double, List<int>)>{(0, -1): (0, const [])};
    for (var line = 0; line < lines.length; line++) {
      final next = <(int, int), (double, List<int>)>{};
      states.forEach((state, value) {
        for (var width = 0; width < _widths.length; width++) {
          final height = state.$1 + (tall(line, width) / _step).ceil();
          if (height > room) continue;
          final cost = value.$1 + (width == state.$2 ? 3.0 : 0.0);
          final known = next[(height, width)];
          if (known == null || cost < known.$1) {
            next[(height, width)] = (cost, [...value.$2, width]);
          }
        }
      });
      states = next;
      if (states.isEmpty) break;
    }
    List<int> pick;
    double score, shrink = 1;
    if (states.isEmpty) {
      // Too much text even at its flattest: keep the shape, scale it down.
      pick = [for (final _ in lines) _widths.length - 1];
      var height = 0.0;
      for (var i = 0; i < lines.length; i++) {
        height += tall(i, _widths.length - 1);
      }
      shrink = box.height / height;
      score = 1000 / shrink;
    } else {
      pick = const [];
      score = double.infinity;
      states.forEach((state, value) {
        final left = (room - state.$1) * _step;
        final cost = value.$1 + left * .6;
        if (cost < score) {
          score = cost;
          pick = value.$2;
        }
      });
    }
    var y = 0.0;
    final set = <NoxPosterLine>[];
    for (var i = 0; i < lines.length; i++) {
      final size = sizes[i][pick[i]] * shrink;
      y += (i == 0 ? 0 : gap * shrink) + size * _rise(lines[i]);
      set.add(NoxPosterLine(
          lines[i], _widths[pick[i]], size, -size * _bearing(lines[i]), y));
      y += size * _drop(lines[i]);
    }
    return (score, NoxPosterLayout._(set, y));
  }

  static double _lineAdvance(String line, double width) {
    final words = line.split(' ');
    var sum = (words.length - 1) *
        (_advance('a a', width) - 2 * _advance('a', width));
    for (final word in words) {
      sum += _advance(word, width);
    }
    return math.max(sum, .1);
  }

  static TextPainter _painter(
          String text, double width, double size, Color color) =>
      TextPainter(
          text: TextSpan(
              text: text,
              style:
                  NoxType.style(900, width: width, size: size, color: color)),
          textDirection: TextDirection.ltr,
          textScaler: TextScaler.noScaling,
          maxLines: 1)
        ..layout();

  /// Draws every line; the last one takes [punch].
  void paint(Canvas canvas, Color ink, Color punch) {
    for (final (index, line) in lines.indexed) {
      final last = index == lines.length - 1 && lines.length > 1;
      final painter =
          _painter(line.text, line.width, line.size, last ? punch : ink);
      final base =
          painter.computeDistanceToActualBaseline(TextBaseline.alphabetic);
      painter
        ..paint(canvas, Offset(line.x, line.baseline - base))
        ..dispose();
    }
  }
}

/// A sentence as a poster. It ignores the text size setting: the words already
/// fill the space they are given.
class NoxPoster extends StatelessWidget {
  const NoxPoster(this.text,
      {super.key,
      required this.tone,
      this.semanticsLabel,
      this.alignment = Alignment.topLeft});
  final String text;
  final NoxTone tone;
  final String? semanticsLabel;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) => Semantics(
      label: semanticsLabel ?? text,
      child: CustomPaint(
          size: Size.infinite, painter: _PosterPainter(text, tone, alignment)));
}

class _PosterPainter extends CustomPainter {
  const _PosterPainter(this.text, this.tone, this.alignment);
  final String text;
  final NoxTone tone;
  final Alignment alignment;

  @override
  void paint(Canvas canvas, Size size) {
    final layout = NoxPosterLayout.of(text, size);
    canvas.save();
    canvas.translate(0, (size.height - layout.height) * (alignment.y + 1) / 2);
    layout.paint(canvas, tone.ink, tone.punch);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PosterPainter old) =>
      old.text != text || old.tone != tone || old.alignment != alignment;
}

/// A coloured cover whose letters are holes. [progress] grows the letters
/// until nothing of the cover is left.
class NoxPosterWindow extends StatelessWidget {
  const NoxPosterWindow(this.text,
      {super.key,
      required this.tone,
      required this.progress,
      this.padding = EdgeInsets.zero});
  final String text;
  final NoxTone tone;
  final double progress;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
      child: CustomPaint(
          size: Size.infinite,
          painter: _WindowPainter(text, tone, progress, padding)));
}

class _WindowPainter extends CustomPainter {
  const _WindowPainter(this.text, this.tone, this.progress, this.padding);
  final String text;
  final NoxTone tone;
  final double progress;
  final EdgeInsets padding;

  @override
  void paint(Canvas canvas, Size size) {
    final cover = 1 - ((progress - .62) / .3).clamp(0.0, 1.0);
    if (cover == 0) return;
    final rect = Offset.zero & size;
    final layout = NoxPosterLayout.of(text, padding.deflateSize(size));
    final center = Offset(size.width / 2, size.height * .36);
    final scale = math.exp(progress * 2.5);
    canvas
      ..saveLayer(rect, Paint()..color = Color.fromRGBO(0, 0, 0, cover))
      ..drawRect(rect, Paint()..color = tone.slab)
      ..saveLayer(rect, Paint()..blendMode = BlendMode.dstOut)
      ..translate(center.dx, center.dy)
      ..scale(scale)
      ..translate(padding.left - center.dx, padding.top - center.dy);
    layout.paint(canvas, Colors.black, Colors.black);
    canvas
      ..restore()
      ..restore();
  }

  @override
  bool shouldRepaint(_WindowPainter old) =>
      old.progress != progress ||
      old.text != text ||
      old.tone != tone ||
      old.padding != padding;
}
