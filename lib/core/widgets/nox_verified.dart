import 'package:flutter/material.dart';

import '../localization/app_localizations.dart';
import '../theme/nox_theme.dart';

/// The mark of a verified photo: the NOX eye with a tick for its pupil.
class NoxVerified extends StatelessWidget {
  const NoxVerified({super.key, this.size = 18});

  /// The height; the eye is wider than it is tall.
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
      label: AppLocalizations.of(context).verifiedLabel,
      image: true,
      child: CustomPaint(
          size: Size(size * 1.5, size), painter: const _VerifiedPainter()));
}

class _VerifiedPainter extends CustomPainter {
  const _VerifiedPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final eye = Path()
      ..moveTo(w * .02, h * .5)
      ..quadraticBezierTo(w * .5, -h * .46, w * .98, h * .5)
      ..quadraticBezierTo(w * .5, h * 1.46, w * .02, h * .5)
      ..close();
    Paint line(Color color, double width) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = h * width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas
      // The dark rim keeps it readable on photos and on every slab colour.
      ..drawPath(eye, line(NoxPalette.ground, .16))
      ..drawPath(eye, Paint()..color = NoxPalette.lime)
      ..drawPath(
          Path()
            ..moveTo(w * .35, h * .53)
            ..lineTo(w * .46, h * .70)
            ..lineTo(w * .66, h * .32),
          line(NoxPalette.ground, .15));
  }

  @override
  bool shouldRepaint(_VerifiedPainter old) => false;
}

/// A name, followed by the mark when the photo is verified. A long name is cut
/// before the mark is.
class NoxName extends StatelessWidget {
  const NoxName(this.name,
      {super.key,
      required this.verified,
      this.style,
      this.maxLines,
      this.overflow});
  final String name;
  final bool verified;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;

  @override
  Widget build(BuildContext context) {
    final text =
        Text(name, style: style, maxLines: maxLines, overflow: overflow);
    if (!verified || name.isEmpty) return text;
    final size = DefaultTextStyle.of(context).style.merge(style).fontSize ?? 16;
    final height = MediaQuery.textScalerOf(context).scale(size) * .82;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Flexible(child: text),
      SizedBox(width: height * .4),
      NoxVerified(size: height),
    ]);
  }
}
