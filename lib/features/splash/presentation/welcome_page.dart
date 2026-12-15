import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

class WelcomePage extends StatelessWidget {
  const WelcomePage({super.key});

  static const cream = Color(0xFFFBF5EE);
  static const navy = Color(0xFF0B173F);

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark,
        child: Scaffold(
          backgroundColor: cream,
          body: Stack(
            fit: StackFit.expand,
            children: [
              const WelcomeBackground(),
              SafeArea(
                child: LayoutBuilder(builder: (context, constraints) {
                  final minimumHeight = 480.0 +
                      (MediaQuery.textScalerOf(context).scale(80) - 80)
                          .clamp(0, 320);
                  return SingleChildScrollView(
                    child: ConstrainedBox(
                      constraints:
                          BoxConstraints(minHeight: constraints.maxHeight),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 440),
                          child: SizedBox(
                            height: constraints.maxHeight < minimumHeight
                                ? minimumHeight
                                : constraints.maxHeight,
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 24),
                              child: Column(
                                children: [
                                  const Spacer(flex: 3),
                                  SizedBox(
                                    height: constraints.maxHeight * .34,
                                    child: FractionallySizedBox(
                                      widthFactor: .76,
                                      child: Image.asset(
                                          'assets/branding/nox_brand_overlay.png',
                                          fit: BoxFit.contain),
                                    ),
                                  ),
                                  const Spacer(flex: 2),
                                  _WelcomeButton(
                                      label: 'Hesap Oluştur',
                                      primary: true,
                                      onPressed: () =>
                                          context.go('/auth/register')),
                                  const SizedBox(height: 12),
                                  _WelcomeButton(
                                      label: 'Giriş Yap',
                                      primary: false,
                                      onPressed: () =>
                                          context.go('/auth/login')),
                                  const SizedBox(height: 32),
                                  const Text(
                                      'Gerçek bağlantılar daha derinde başlar.',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                          color: navy,
                                          fontSize: 12,
                                          fontFamily: 'sans-serif',
                                          height: 1.4)),
                                  const SizedBox(height: 28),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ],
          ),
        ),
      );
}

class _WelcomeButton extends StatelessWidget {
  const _WelcomeButton(
      {required this.label, required this.primary, required this.onPressed});
  final String label;
  final bool primary;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        height: 52,
        child: FilledButton(
          onPressed: onPressed,
          style: FilledButton.styleFrom(
            backgroundColor: primary ? WelcomePage.navy : WelcomePage.cream,
            foregroundColor: primary ? Colors.white : WelcomePage.navy,
            shape: const StadiumBorder(),
            textStyle: const TextStyle(
                fontFamily: 'sans-serif',
                fontSize: 14,
                fontWeight: FontWeight.w600),
          ),
          child: Row(
            children: [
              if (primary) const SizedBox(width: 24),
              Expanded(child: Text(label, textAlign: TextAlign.center)),
              if (primary) const Icon(Icons.arrow_forward, size: 24),
            ],
          ),
        ),
      );
}

/// Static curves confined to the opening screens; auth keeps its own background.
class WelcomeBackground extends StatelessWidget {
  const WelcomeBackground({super.key});

  @override
  Widget build(BuildContext context) => const IgnorePointer(
        child: CustomPaint(painter: _WelcomeBackgroundPainter()),
      );
}

class _WelcomeBackgroundPainter extends CustomPainter {
  const _WelcomeBackgroundPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
        rect,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFEDE9F1), WelcomePage.cream, Color(0xFFFBE0CB)],
            stops: [0, .5, 1],
          ).createShader(rect));
    final lavender = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width * .26, 0)
      ..cubicTo(size.width * .24, size.height * .2, size.width * .08,
          size.height * .28, 0, size.height * .33)
      ..close();
    canvas.drawPath(lavender,
        Paint()..color = const Color(0xFFBDB8D5).withValues(alpha: .48));
    final peach = Path()
      ..moveTo(size.width, size.height * .48)
      ..cubicTo(size.width * .55, size.height * .59, size.width * .36,
          size.height * .77, size.width * .16, size.height)
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(
        peach,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [Color(0x33F6C7AC), Color(0x77F5C6AB)],
          ).createShader(rect));
    final lowerLavender = Path()
      ..moveTo(size.width, size.height * .72)
      ..cubicTo(size.width * .72, size.height * .78, size.width * .58,
          size.height * .89, size.width * .57, size.height)
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(
        lowerLavender,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0x00BDB8D5), Color(0xCCBDB8D5)],
          ).createShader(rect));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
