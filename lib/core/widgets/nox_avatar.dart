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

/// The figure a member chose, drawn in code; null draws a plain silhouette. [gaze] turns the eyes from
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
          painter: _AvatarPainter(
              memberAvatars.contains(avatar) ? avatar : null,
              noxToneOf(uid),
              gaze.clamp(-1.0, 1.0),
              mood.clamp(-1.0, 1.0),
              open)));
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
  final String? id;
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

  /// Draws a person: hair behind, body, head, hair in front, then the face.
  /// Without a known figure it is a plain silhouette that claims nothing.
  void draw(String? id) {
    if (id == null) return _silhouette();
    final (tone, shade, hairColor) = _looks[id]!;
    skin = Paint()..color = tone;
    dusk = Paint()..color = shade;
    hair = Paint()..color = hairColor;
    final woman = womanAvatars.contains(id);
    _hairBehind(id);
    _bust(woman);
    if (id == 'womanScarf') _scarf();
    _head(woman, ears: !_earsCovered.contains(id));
    _hairInFront(id);
    _face(id, woman);
  }

  static const _earsCovered = {
    'womanLong', 'womanBob', 'womanFringe', 'womanWaves', 'womanScarf' //
  };
  late Paint skin, dusk, hair;

  static const _fair = Color(0xFFF8D0AE), _fairShade = Color(0xFFE9B28A);
  static const _tan = Color(0xFFE6AC80), _tanShade = Color(0xFFCB8B5F);
  static const _brown = Color(0xFFB97C53), _brownShade = Color(0xFF9A6240);
  static const _black = Color(0xFF231C2B), _chestnut = Color(0xFF5E3521);
  static const _copper = Color(0xFFB4532A), _blond = Color(0xFFEDBB58);
  static const _looks = <String, (Color, Color, Color)>{
    'womanBun': (_fair, _fairShade, _chestnut),
    'womanLong': (_tan, _tanShade, _black),
    'womanBob': (_fair, _fairShade, _copper),
    'womanCurls': (_brown, _brownShade, _black),
    'womanPonytail': (_fair, _fairShade, _blond),
    'womanFringe': (_fair, _fairShade, _black),
    'womanWaves': (_tan, _tanShade, _blond),
    'womanScarf': (_tan, _tanShade, _black),
    'manQuiff': (_fair, _fairShade, _chestnut),
    'manBeard': (_fair, _fairShade, _copper),
    'manShort': (_brown, _brownShade, _black),
    'manCurls': (_tan, _tanShade, _black),
    'manGlasses': (_fair, _fairShade, _black),
    'manCap': (_tan, _tanShade, _chestnut),
    'manLong': (_tan, _tanShade, _chestnut),
    'manMoustache': (_tan, _tanShade, _black),
  };

  void _silhouette() {
    canvas.drawPath(_shoulders(34), body);
    _box(28, 18, 44, 54, 22, body);
    _eyes(50, 46, 10, 6.5);
    _mouth(50, 60, 7, () => _smile(50, 60, 6, 4));
  }

  Path _shoulders(double half) => Path()
    ..moveTo(50 - half, 92)
    ..quadraticBezierTo(50 - half, 76, 50 - half * .4, 74)
    ..lineTo(50 + half * .4, 74)
    ..quadraticBezierTo(50 + half, 76, 50 + half, 92)
    ..quadraticBezierTo(50 + half, 99, 50 + half - 7, 99)
    ..lineTo(50 - half + 7, 99)
    ..quadraticBezierTo(50 - half, 99, 50 - half, 92)
    ..close();

  void _bust(bool woman) {
    canvas.drawPath(_shoulders(woman ? 30 : 41), body);
    final half = woman ? 6.5 : 10.5;
    _box(50 - half, 60, half * 2, 22, half, dusk);
    if (woman) {
      // An open neckline.
      canvas.drawArc(
          const Rect.fromLTRB(38, 66, 62, 88), 0, math.pi, true, dusk);
    } else {
      // A collar.
      for (final side in const [-1.0, 1.0]) {
        canvas.drawPath(
            Path()
              ..moveTo(50, 87)
              ..lineTo(50 + side * 12, 73)
              ..lineTo(50 + side * 18, 81)
              ..lineTo(50 + side * 9, 91)
              ..close(),
            detail);
      }
    }
  }

  void _head(bool woman, {bool ears = true}) {
    if (ears) {
      _dot(28, 49, 5, dusk);
      _dot(72, 49, 5, dusk);
    }
    canvas.drawPath(
        woman
            ? (Path()
              ..moveTo(29, 42)
              ..cubicTo(29, 10, 71, 10, 71, 42)
              ..cubicTo(71, 60, 60, 73, 50, 73)
              ..cubicTo(40, 73, 29, 60, 29, 42)
              ..close())
            : (Path()
              ..moveTo(28, 40)
              ..cubicTo(28, 12, 72, 12, 72, 40)
              ..lineTo(72, 56)
              ..quadraticBezierTo(70, 68, 59, 73)
              ..quadraticBezierTo(50, 76, 41, 73)
              ..quadraticBezierTo(30, 68, 28, 56)
              ..close()),
        skin);
  }

  void _hairBehind(String id) {
    switch (id) {
      case 'womanBun':
        _dot(50, 11, 11, hair);
      case 'womanLong':
        _box(20, 13, 60, 76, 28, hair);
      case 'womanBob':
        canvas.drawPath(
            Path()
              ..moveTo(22, 40)
              ..cubicTo(22, 4, 78, 4, 78, 40)
              ..lineTo(83, 66)
              ..quadraticBezierTo(70, 74, 50, 70)
              ..quadraticBezierTo(30, 74, 17, 66)
              ..close(),
            hair);
      case 'womanCurls':
        for (final (x, y, r) in const [
          (50.0, 18.0, 15.0), (34.0, 21.0, 14.0), (66.0, 21.0, 14.0), //
          (23.0, 33.0, 13.0), (77.0, 33.0, 13.0), (18.0, 48.0, 13.0),
          (82.0, 48.0, 13.0), (21.0, 63.0, 12.0), (79.0, 63.0, 12.0)
        ]) {
          _dot(x, y, r, hair);
        }
      case 'womanPonytail':
        canvas.drawPath(
            Path()
              ..moveTo(62, 14)
              ..cubicTo(88, 6, 98, 34, 86, 54)
              ..quadraticBezierTo(82, 64, 90, 72)
              ..cubicTo(70, 72, 68, 50, 72, 36)
              ..close(),
            hair);
        _dot(67, 18, 5, detail);
      case 'womanFringe':
        _box(22, 12, 56, 68, 26, hair);
        _box(22, 50, 56, 30, 5, hair);
      case 'womanWaves':
        _box(22, 12, 56, 60, 27, hair);
        for (final side in const [-1.0, 1.0]) {
          for (final (x, y) in const [
            (25.0, 42.0), (29.0, 56.0), (26.0, 70.0), (30.0, 82.0) //
          ]) {
            _dot(50 + side * x, y, 10, hair);
          }
        }
      case 'manLong':
        _box(22, 13, 56, 64, 25, hair);
    }
  }

  /// Hair from ear to ear over the top; [line] shapes its lower edge from the
  /// right temple back to the left one.
  void _crown(void Function(Path path) line, {double top = 0, double y = 46}) {
    final path = Path()
      ..moveTo(26, y)
      ..cubicTo(23, top, 77, top, 74, y);
    line(path);
    canvas.drawPath(path..close(), hair);
  }

  void _hairInFront(String id) {
    switch (id) {
      case 'womanBun':
        _crown((p) => p
          ..quadraticBezierTo(70, 28, 50, 27)
          ..quadraticBezierTo(30, 28, 26, 46));
        _dot(28, 57, 2.8, detail);
        _dot(72, 57, 2.8, detail);
      case 'womanLong':
        // Parted in the middle.
        _crown(
            (p) => p
              ..quadraticBezierTo(66, 36, 50, 22)
              ..quadraticBezierTo(34, 36, 26, 56),
            y: 56);
      case 'womanBob':
        _crown(
            (p) => p
              ..quadraticBezierTo(66, 40, 60, 23)
              ..quadraticBezierTo(46, 38, 26, 48),
            y: 48);
      case 'womanCurls':
        for (final (x, y, r) in const [
          (36.0, 26.0, 8.0), (47.0, 23.0, 8.0), (58.0, 23.0, 8.0), //
          (67.0, 28.0, 7.0), (30.0, 34.0, 6.0)
        ]) {
          _dot(x, y, r, hair);
        }
        canvas
          ..drawCircle(const Offset(27, 60), 4, _ring(detail))
          ..drawCircle(const Offset(73, 60), 4, _ring(detail));
      case 'womanPonytail':
        _crown((p) => p
          ..quadraticBezierTo(72, 30, 56, 25)
          ..quadraticBezierTo(36, 27, 26, 46));
        _dot(28, 57, 2.8, detail);
        _dot(72, 57, 2.8, detail);
      case 'womanFringe':
        _crown(
            (p) => p
              ..lineTo(69, 37)
              ..lineTo(31, 37)
              ..lineTo(26, 50),
            y: 50);
      case 'womanWaves':
        _crown(
            (p) => p
              ..quadraticBezierTo(62, 40, 42, 22)
              ..quadraticBezierTo(36, 36, 26, 52),
            y: 52);
      case 'manQuiff':
        _crown(
            (p) => p
              ..lineTo(70, 34)
              ..quadraticBezierTo(50, 28, 30, 34)
              ..lineTo(26, 46),
            top: 8);
        _soft(
            Path()
              ..moveTo(28, 28)
              ..cubicTo(24, 10, 44, 4, 74, 6)
              ..quadraticBezierTo(80, 18, 72, 29)
              ..close(),
            4,
            hair);
      case 'manBeard':
        _crown((p) => p
          ..lineTo(70, 33)
          ..quadraticBezierTo(52, 24, 30, 33)
          ..lineTo(26, 46));
        _beard();
      case 'manShort':
        _crown(
            (p) => p
              ..lineTo(70, 34)
              ..quadraticBezierTo(64, 27, 50, 27)
              ..quadraticBezierTo(36, 27, 30, 34)
              ..lineTo(26, 44),
            top: 5,
            y: 44);
      case 'manCurls':
        for (final (x, y, r) in const [
          (31.0, 28.0, 8.0), (40.0, 20.0, 10.0), (52.0, 17.0, 10.0), //
          (63.0, 20.0, 9.0), (70.0, 29.0, 7.0), (46.0, 27.0, 7.0),
          (58.0, 26.0, 7.0)
        ]) {
          _dot(x, y, r, hair);
        }
        _stubble();
      case 'manGlasses':
        _crown((p) => p
          ..lineTo(70, 36)
          ..quadraticBezierTo(48, 34, 38, 22)
          ..quadraticBezierTo(34, 32, 30, 36)
          ..lineTo(26, 46));
      case 'manCap':
        _box(26, 36, 5, 13, 2, hair);
        _box(69, 36, 5, 13, 2, hair);
        canvas.drawPath(
            Path()
              ..moveTo(25, 35)
              ..cubicTo(25, 2, 75, 2, 75, 35)
              ..close(),
            detail);
        _box(20, 30, 60, 8, 4, body);
        _dot(50, 11, 3, body);
      case 'manLong':
        _crown(
            (p) => p
              ..quadraticBezierTo(68, 36, 50, 23)
              ..quadraticBezierTo(32, 36, 26, 58),
            y: 58);
        _beard();
      case 'manMoustache':
        _crown((p) => p
          ..lineTo(70, 32)
          ..lineTo(50, 27)
          ..lineTo(30, 32)
          ..lineTo(26, 46));
    }
  }

  Paint _ring(Paint paint) => Paint()
    ..color = paint.color
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.2;

  void _beard() => canvas.drawPath(
      Path()
        ..moveTo(28, 48)
        ..quadraticBezierTo(34, 58, 42, 56)
        ..quadraticBezierTo(50, 52, 58, 56)
        ..quadraticBezierTo(66, 58, 72, 48)
        ..lineTo(72, 60)
        ..cubicTo(70, 74, 60, 81, 50, 81)
        ..cubicTo(40, 81, 30, 74, 28, 60)
        ..close(),
      hair);

  void _stubble() => canvas.drawPath(
      Path()
        ..moveTo(28, 54)
        ..quadraticBezierTo(38, 60, 50, 57)
        ..quadraticBezierTo(62, 60, 72, 54)
        ..quadraticBezierTo(70, 68, 59, 73)
        ..quadraticBezierTo(50, 76, 41, 73)
        ..quadraticBezierTo(30, 68, 28, 54)
        ..close(),
      Paint()..color = hair.color.withValues(alpha: .22));

  void _scarf() {
    canvas.drawPath(
        Path()
          ..moveTo(21, 44)
          ..cubicTo(21, 2, 79, 2, 79, 44)
          ..cubicTo(79, 66, 74, 74, 82, 88)
          ..quadraticBezierTo(50, 98, 18, 88)
          ..cubicTo(26, 74, 21, 66, 21, 44)
          ..close(),
        detail);
    _stroke(
        Path()
          ..moveTo(33, 75)
          ..quadraticBezierTo(52, 90, 76, 80),
        2,
        Paint()..color = _dark.color.withValues(alpha: .35));
  }

  void _face(String id, bool woman) {
    final ink =
        id == 'womanScarf' || id == 'womanPonytail' || id == 'womanWaves'
            ? (Paint()..color = _chestnut)
            : hair;
    for (final side in const [-1.0, 1.0]) {
      double x(double v) => 50 + side * v;
      if (woman) {
        // Lashes and thin raised brows.
        _stroke(
            Path()
              ..moveTo(x(15.5), 43.5)
              ..lineTo(x(18.8), 41),
            2);
        if (id != 'womanFringe') {
          _stroke(
              Path()
                ..moveTo(x(6), 37)
                ..quadraticBezierTo(x(11), 33.5, x(16), 36.5),
              1.8,
              ink);
        }
        _dot(x(15), 57, 3.6,
            Paint()..color = const Color(0xFFE8475F).withValues(alpha: .3));
      } else {
        _stroke(
            Path()
              ..moveTo(x(5.5), 38)
              ..lineTo(x(15.5), 37),
            3.4,
            ink);
      }
    }
    _eyes(50, 46, 10, 6.2);
    if (id == 'manGlasses') {
      for (final x in const [40.0, 60.0]) {
        canvas.drawCircle(Offset(x, 46), 8.6, _ring(_dark));
      }
      _stroke(
          Path()
            ..moveTo(48.6, 45)
            ..lineTo(51.4, 45),
          2.2);
    }
    _stroke(
        Path()
          ..moveTo(50 + gaze, 51)
          ..quadraticBezierTo(52.5 + gaze, 55, 49.5 + gaze, 55),
        1.7,
        dusk);
    if (id == 'manMoustache') {
      canvas.drawPath(
          Path()
            ..moveTo(50, 58)
            ..quadraticBezierTo(60, 55, 66, 62)
            ..quadraticBezierTo(57, 66, 50, 62)
            ..quadraticBezierTo(43, 66, 34, 62)
            ..quadraticBezierTo(40, 55, 50, 58)
            ..close(),
          hair);
      return _mouth(50, 67, 5, () => _smile(50, 67, 4, 2.5));
    }
    if (!woman) return _mouth(50, 63, 7, () => _smile(50, 63, 7, 4));
    _mouth(
        50,
        62,
        6.5,
        () => canvas.drawPath(
            Path()
              ..moveTo(43.5, 61.5)
              ..quadraticBezierTo(47, 59, 50, 60.8)
              ..quadraticBezierTo(53, 59, 56.5, 61.5)
              ..quadraticBezierTo(50, 68.5, 43.5, 61.5)
              ..close(),
            Paint()..color = const Color(0xFFD23B55)));
  }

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

  void _soft(Path path, double round, Paint paint) {
    canvas.drawPath(path, paint);
    _stroke(path, round, paint);
  }
}

/// Choice of figure for setup and editing, limited to the member's [gender].
class NoxAvatarPicker extends StatelessWidget {
  const NoxAvatarPicker(
      {super.key,
      required this.uid,
      required this.gender,
      required this.selected,
      required this.label,
      required this.onSelected});
  final String uid;
  final String? gender, selected;
  final String Function(String id) label;
  final ValueChanged<String>? onSelected;

  @override
  Widget build(BuildContext context) {
    final tone = noxToneOf(uid);
    final current = avatarFor(uid, selected, gender);
    return LayoutBuilder(builder: (context, box) {
      const gap = 10.0;
      final side = (box.maxWidth - gap * 3) / 4;
      return Wrap(spacing: gap, runSpacing: gap, children: [
        for (final id in avatarsFor(gender))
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
                              padding: EdgeInsets.all(side * .08),
                              child: NoxAvatar(uid: uid, avatar: id))))))
      ]);
    });
  }
}
