import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../features/discovery/domain/member_avatar.dart';
import '../theme/nox_theme.dart';
import 'nox_emblem.dart';

/// Body and detail colours that stay clear on each slab, white eyes included.
(Color body, Color detail) _paints(NoxTone tone) => switch (tone) {
      NoxTone.tomato => (NoxPalette.lilac, NoxPalette.ground),
      NoxTone.lilac => (NoxPalette.cobalt, NoxPalette.lime),
      NoxTone.forest => (NoxPalette.pink, NoxPalette.tomato),
      NoxTone.cobalt => (NoxPalette.pink, NoxPalette.lime),
      NoxTone.pink => (NoxPalette.tomato, NoxPalette.cobalt),
      _ => (NoxPalette.cobalt, NoxPalette.pink),
    };

/// The character a member chose, drawn in code. [gaze] turns the eyes from
/// left (-1) to right (1), [mood] the mouth from sad (-1) to happy (1), and
/// [open] closes the eyes for a blink.
class NoxAvatar extends StatelessWidget {
  const NoxAvatar(
      {super.key,
      required this.uid,
      this.avatar,
      this.gaze = 0,
      this.mood = 0,
      this.open = 1});
  final String uid;
  final String? avatar;
  final double gaze, mood, open;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
      child: CustomPaint(
          size: Size.infinite,
          painter: _AvatarPainter(avatarOf(uid, avatar), noxToneOf(uid),
              gaze.clamp(-1.0, 1.0), mood.clamp(-1.0, 1.0), open)));
}

/// A [NoxAvatar] that breathes and blinks now and then. When [guessed] turns
/// from null it hops for a right guess and shakes its head for a wrong one.
class NoxLiveAvatar extends StatefulWidget {
  const NoxLiveAvatar(
      {super.key, required this.uid, this.avatar, this.gaze = 0, this.guessed});
  final String uid;
  final String? avatar;
  final double gaze;
  final bool? guessed;

  @override
  State<NoxLiveAvatar> createState() => _NoxLiveAvatarState();
}

class _NoxLiveAvatarState extends State<NoxLiveAvatar>
    with TickerProviderStateMixin {
  late final _idle = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 900));
  late final _react = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 800));
  Timer? _pause;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _pause?.cancel();
    // Short moves with rests between them: calm to look at, light on battery.
    if (!MediaQuery.disableAnimationsOf(context) && TickerMode.of(context)) {
      _pause = Timer.periodic(
          const Duration(milliseconds: 3400), (_) => _idle.forward(from: 0));
    }
  }

  @override
  void didUpdateWidget(NoxLiveAvatar old) {
    super.didUpdateWidget(old);
    if (old.guessed == null &&
        widget.guessed != null &&
        !MediaQuery.disableAnimationsOf(context)) {
      _react.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _pause?.cancel();
    _idle.dispose();
    _react.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
      builder: (context, box) => AnimatedBuilder(
          animation: Listenable.merge([_idle, _react]),
          builder: (context, _) {
            final breath = math.sin(math.pi * _idle.value) * .025;
            final blink =
                math.sin(math.pi * ((_idle.value - .35) / .3).clamp(0.0, 1.0));
            final t = _react.value, right = widget.guessed ?? false;
            final wave = math.sin(2 * math.pi * t) * (1 - t);
            final hop = right
                ? math.sin(2 * math.pi * t).abs() *
                    (1 - t * .4) *
                    math.min(box.maxHeight, 200) *
                    .11
                : 0.0;
            return Transform(
                alignment: Alignment.bottomCenter,
                transform: Matrix4.translationValues(0, -hop, 0)
                  ..rotateZ(right
                      ? wave * .1
                      : math.sin(6 * math.pi * t) * (1 - t) * .09)
                  ..scaleByDouble(1 + breath, 1 - breath, 1, 1),
                child: NoxAvatar(
                    uid: widget.uid,
                    avatar: widget.avatar,
                    gaze: widget.gaze,
                    mood: widget.gaze.abs() > .3
                        ? widget.gaze
                        : right
                            ? 1
                            : 0,
                    open: 1 - blink * .94));
          }));
}

class _AvatarPainter extends CustomPainter {
  const _AvatarPainter(this.id, this.tone, this.gaze, this.mood, this.open);
  final String id;
  final NoxTone tone;
  final double gaze, mood, open;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final unit = size.shortestSide / 100;
    canvas
      ..save()
      ..translate((size.width - unit * 100) / 2, (size.height - unit * 100) / 2)
      ..scale(unit);
    final (body, detail) = _paints(tone);
    _Sketch(canvas, body, detail, gaze, mood, open).draw(id);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_AvatarPainter old) =>
      old.id != id ||
      old.tone != tone ||
      old.gaze != gaze ||
      old.mood != mood ||
      old.open != open;
}

/// Draws on a 100 x 100 board.
class _Sketch {
  _Sketch(
      this.canvas, Color body, Color detail, this.gaze, this.mood, this.open)
      : body = Paint()..color = body,
        detail = Paint()..color = detail;
  final Canvas canvas;
  final Paint body, detail;
  final double gaze, mood, open;
  static final _dark = Paint()..color = NoxPalette.ground;
  static final _white = Paint()..color = Colors.white;

  void draw(String id) => switch (id) {
        'cloud' => _cloud(),
        'star' => _star(),
        'moon' => _moon(),
        'sun' => _sun(),
        'ghost' => _ghost(),
        'cat' => _cat(),
        'owl' => _owl(),
        'mushroom' => _mushroom(),
        'cactus' => _cactus(),
        'robot' => _robot(),
        'frog' => _frog(),
        _ => _flame(),
      };

  void _dot(double x, double y, double r, Paint paint) =>
      canvas.drawCircle(Offset(x, y), r, paint);

  void _box(double l, double t, double w, double h, double r, Paint paint) =>
      canvas.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTWH(l, t, w, h), Radius.circular(r)),
          paint);

  void _eyes(double x, double y, double gap, double r) {
    for (final side in const [-1, 1]) {
      final center = x + side * gap;
      canvas
        ..save()
        ..translate(center, y)
        ..scale(1, open);
      _dot(0, 0, r, _white);
      _dot(gaze * r * .42, r * .1, r * .52, _dark);
      canvas.restore();
    }
  }

  /// The [calm] mouth of a character, or a laugh or a frown in its place.
  void _mouth(double x, double y, double w, VoidCallback calm) {
    if (mood > .3) {
      _laugh(x, y - 1, w);
    } else if (mood < -.3) {
      _smile(x, y + 5, w, -w * .9);
    } else {
      calm();
    }
  }

  void _stroke(Path path, double width, [Paint? paint]) => canvas.drawPath(
      path,
      Paint()
        ..color = (paint ?? _dark).color
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = width);

  void _smile(double x, double y, double w, [double depth = 7]) => _stroke(
      Path()
        ..moveTo(x - w, y)
        ..quadraticBezierTo(x, y + depth, x + w, y),
      3);

  void _laugh(double x, double y, double w) => canvas.drawPath(
      Path()
        ..moveTo(x - w, y)
        ..lineTo(x + w, y)
        ..arcToPoint(Offset(x - w, y), radius: Radius.circular(w))
        ..close(),
      _dark);

  void _cheeks(double x, double y, double gap) {
    _dot(x - gap, y, 4.5, detail);
    _dot(x + gap, y, 4.5, detail);
  }

  /// A star or sun outline with soft corners.
  Path _burst(int points, double outer, double inner, double cx, double cy) {
    final path = Path();
    for (var i = 0; i < points * 2; i++) {
      final radius = i.isEven ? outer : inner;
      final angle = -math.pi / 2 + i * math.pi / points;
      final x = cx + radius * math.cos(angle),
          y = cy + radius * math.sin(angle);
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    return path..close();
  }

  void _soft(Path path, double round, Paint paint) {
    canvas.drawPath(path, paint);
    _stroke(path, round, paint);
  }

  void _cloud() {
    _dot(28, 60, 22, body);
    _dot(50, 42, 28, body);
    _dot(74, 58, 21, body);
    _box(10, 54, 84, 32, 16, body);
    _eyes(50, 50, 12, 9);
    _mouth(50, 66, 10, () => _laugh(50, 66, 8));
    _cheeks(50, 66, 25);
  }

  void _star() {
    _soft(_burst(5, 43, 22, 50, 53), 9, body);
    _eyes(50, 48, 10, 8);
    _mouth(50, 62, 8, () => _smile(50, 62, 8));
  }

  void _moon() {
    final disc = Path()
      ..addOval(Rect.fromCircle(center: const Offset(48, 50), radius: 44));
    final bite = Path()
      ..addOval(Rect.fromCircle(center: const Offset(76, 34), radius: 32));
    canvas.drawPath(Path.combine(PathOperation.difference, disc, bite), body);
    canvas.drawPath(_burst(4, 11, 3.5, 78, 30), detail);
    _eyes(27, 52, 8.5, 7);
    _mouth(32, 68, 7, () => _smile(32, 68, 7));
  }

  void _sun() {
    canvas.drawPath(_burst(12, 49, 34, 50, 50), detail);
    _dot(50, 50, 35, body);
    // Sunglasses.
    _box(20, 38, 27, 17, 7, _dark);
    _box(53, 38, 27, 17, 7, _dark);
    _stroke(
        Path()
          ..moveTo(45, 43)
          ..lineTo(55, 43),
        4);
    for (final x in const [26.0, 59.0]) {
      _stroke(
          Path()
            ..moveTo(x + gaze * 3, 48)
            ..lineTo(x + 6 + gaze * 3, 43),
          2.6,
          _white);
    }
    _mouth(50, 65, 11, () => _smile(50, 66, 12, 10));
  }

  void _ghost() {
    final path = Path()
      ..moveTo(16, 92)
      ..lineTo(16, 44)
      ..arcToPoint(const Offset(84, 44), radius: const Radius.circular(34))
      ..lineTo(84, 92);
    for (var i = 0; i < 3; i++) {
      final x = 84 - i * 22.67;
      path.quadraticBezierTo(x - 5.6, 78, x - 11.3, 88);
      path.quadraticBezierTo(x - 17, 98, x - 22.67, 92 - (i == 2 ? 0 : 2));
    }
    canvas.drawPath(path..close(), body);
    _eyes(50, 42, 13, 10);
    _mouth(
        50,
        60,
        10,
        () => canvas.drawOval(
            Rect.fromCenter(
                center: const Offset(50, 63), width: 12, height: 15),
            _dark));
    _cheeks(50, 58, 25);
  }

  void _cat() {
    for (final flip in const [1.0, -1.0]) {
      double x(double v) => 50 + flip * v;
      _soft(
          Path()
            ..moveTo(x(-34), 46)
            ..lineTo(x(-33), 13)
            ..lineTo(x(-8), 28)
            ..close(),
          7,
          body);
      canvas.drawPath(
          Path()
            ..moveTo(x(-28), 32)
            ..lineTo(x(-28), 20)
            ..lineTo(x(-18), 27)
            ..close(),
          detail);
    }
    _box(12, 24, 76, 68, 33, body);
    _eyes(50, 52, 17, 11);
    canvas.drawPath(
        Path()
          ..moveTo(45, 65)
          ..lineTo(55, 65)
          ..lineTo(50, 70)
          ..close(),
        detail);
    _mouth(50, 74, 9, () {
      _smile(44, 73, 6, 7);
      _smile(56, 73, 6, 7);
    });
  }

  void _owl() {
    canvas.drawPath(
        Path()
          ..moveTo(14, 12)
          ..quadraticBezierTo(50, 30, 86, 12)
          ..lineTo(86, 60)
          ..quadraticBezierTo(84, 94, 50, 94)
          ..quadraticBezierTo(16, 94, 14, 60)
          ..close(),
        body);
    _dot(32, 44, 19, detail);
    _dot(68, 44, 19, detail);
    _eyes(50, 44, 18, 14);
    canvas.drawPath(
        Path()
          ..moveTo(43, 55)
          ..lineTo(57, 55)
          ..lineTo(50, 68)
          ..close(),
        _dark);
    for (final x in const [38.0, 50.0, 62.0]) {
      _smile(x, 78, 4, 5);
    }
  }

  void _mushroom() {
    _box(29, 46, 42, 47, 18, _white);
    canvas.drawPath(
        Path()
          ..moveTo(6, 52)
          ..quadraticBezierTo(8, 8, 50, 8)
          ..quadraticBezierTo(92, 8, 94, 52)
          ..quadraticBezierTo(94, 60, 84, 60)
          ..lineTo(16, 60)
          ..quadraticBezierTo(6, 60, 6, 52)
          ..close(),
        body);
    _dot(30, 34, 8, detail);
    _dot(56, 22, 7, detail);
    _dot(76, 42, 6, detail);
    _dot(42 + gaze * 2, 71, 4, _dark);
    _dot(58 + gaze * 2, 71, 4, _dark);
    _mouth(50, 79, 6, () => _smile(50, 79, 6, 5));
  }

  void _cactus() {
    for (final path in [
      Path()
        ..moveTo(50, 70)
        ..lineTo(26, 70)
        ..quadraticBezierTo(16, 70, 16, 60)
        ..lineTo(16, 48),
      Path()
        ..moveTo(50, 60)
        ..lineTo(74, 60)
        ..quadraticBezierTo(84, 60, 84, 50)
        ..lineTo(84, 36)
    ]) {
      _stroke(path, 14, body);
    }
    _box(29, 14, 42, 80, 21, body);
    canvas.drawPath(_burst(6, 12, 7, 50, 12), detail);
    _dot(50, 12, 4, _white);
    _eyes(50, 42, 10, 8.5);
    _mouth(50, 57, 9, () => _laugh(50, 57, 7));
  }

  void _robot() {
    _stroke(
        Path()
          ..moveTo(50, 24)
          ..lineTo(50, 12),
        5,
        body);
    _dot(50, 9, 7, detail);
    _box(5, 46, 12, 22, 6, detail);
    _box(83, 46, 12, 22, 6, detail);
    _box(13, 22, 74, 70, 20, body);
    _box(22, 34, 56, 28, 14, _dark);
    _eyes(50, 48, 14, 8);
    _mouth(50, 73, 10, () {
      _box(34, 71, 32, 11, 5, _white);
      for (final x in const [42.0, 50.0, 58.0]) {
        _stroke(
            Path()
              ..moveTo(x, 72)
              ..lineTo(x, 81),
            2);
      }
    });
  }

  void _frog() {
    _dot(28, 32, 19, body);
    _dot(72, 32, 19, body);
    canvas.drawOval(const Rect.fromLTRB(6, 30, 94, 92), body);
    _eyes(50, 31, 22, 13);
    _mouth(50, 62, 17, () => _smile(50, 60, 25, 18));
    _cheeks(50, 58, 36);
  }

  void _flame() {
    canvas.drawPath(
        Path()
          ..moveTo(54, 4)
          ..cubicTo(60, 24, 86, 34, 86, 62)
          ..cubicTo(86, 84, 70, 95, 50, 95)
          ..cubicTo(30, 95, 14, 84, 14, 62)
          ..cubicTo(14, 46, 24, 40, 27, 26)
          ..cubicTo(34, 30, 38, 34, 39, 40)
          ..cubicTo(50, 32, 54, 20, 54, 4)
          ..close(),
        body);
    canvas.drawOval(const Rect.fromLTRB(32, 80, 68, 95), detail);
    _eyes(50, 55, 13, 10);
    _mouth(50, 69, 9, () => _laugh(50, 69, 7));
  }
}

/// Choice of character for setup and editing.
class NoxAvatarPicker extends StatelessWidget {
  const NoxAvatarPicker(
      {super.key,
      required this.uid,
      required this.selected,
      required this.label,
      required this.onSelected});
  final String uid;
  final String? selected;
  final String Function(String id) label;
  final ValueChanged<String>? onSelected;

  @override
  Widget build(BuildContext context) {
    final tone = noxToneOf(uid);
    final current = avatarOf(uid, selected);
    return LayoutBuilder(builder: (context, box) {
      const gap = 10.0;
      final side = (box.maxWidth - gap * 3) / 4;
      return Wrap(spacing: gap, runSpacing: gap, children: [
        for (final id in memberAvatars)
          Semantics(
              button: true,
              selected: id == current,
              label: label(id),
              child: SizedBox.square(
                  dimension: side,
                  child: Material(
                      color: id == current ? tone.slab : NoxPalette.raised,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(22),
                          side: id == current
                              ? const BorderSide(color: Colors.white, width: 3)
                              : BorderSide.none),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                          key: ValueKey('avatar-$id'),
                          onTap:
                              onSelected == null ? null : () => onSelected!(id),
                          child: Padding(
                              padding: EdgeInsets.all(side * .13),
                              child: NoxAvatar(uid: uid, avatar: id))))))
      ]);
    });
  }
}
