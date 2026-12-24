import 'package:flutter/material.dart';

class GoogleMark extends StatelessWidget {
  const GoogleMark({super.key});

  @override
  Widget build(BuildContext context) => const SizedBox(
        width: 20,
        height: 20,
        child: CustomPaint(painter: _GoogleMarkPainter()),
      );
}

class _GoogleMarkPainter extends CustomPainter {
  const _GoogleMarkPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final rect = Rect.fromCircle(center: center, radius: size.width / 2 - 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4;
    canvas.drawArc(
        rect, -.72, 1.25, false, paint..color = const Color(0xFF4285F4));
    canvas.drawArc(
        rect, .53, .9, false, paint..color = const Color(0xFF34A853));
    canvas.drawArc(
        rect, 1.43, 1.22, false, paint..color = const Color(0xFFFBBC05));
    canvas.drawArc(
        rect, 2.65, 1.92, false, paint..color = const Color(0xFFEA4335));
    canvas.drawLine(
      Offset(center.dx + 2, center.dy),
      Offset(size.width, center.dy),
      paint
        ..color = const Color(0xFF4285F4)
        ..strokeCap = StrokeCap.butt,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
