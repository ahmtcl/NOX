import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/localization/app_localizations.dart';
import '../../splash/presentation/welcome_page.dart';
import '../application/auth_controller.dart';
import '../domain/auth_user.dart';
import 'widgets/auth_scaffold.dart';

class RegisterPage extends ConsumerWidget {
  const RegisterPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(authControllerProvider);
    ref.listen(authControllerProvider, (_, next) {
      if (next.status == AuthStatus.authenticated) context.go('/profile/setup');
      if (next.status == AuthStatus.verificationRequired) {
        context.go('/auth/verify-email');
      }
      if (next.status == AuthStatus.error) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.authError(next.errorCode))),
        );
      }
    });

    return AuthScaffold(
      title: l10n.authWelcome,
      mode: AuthMode.register,
      showLoginReference: true,
      onModeChanged: (mode) {
        if (mode == AuthMode.login) context.go('/auth/login');
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _RegisterMethod(
            icon: const _GoogleMark(),
            label: l10n.continueWithGoogle,
            loading: state.isLoading,
            onPressed: () =>
                ref.read(authControllerProvider.notifier).signInWithGoogle(),
          ),
          const SizedBox(height: 12),
          _RegisterMethod(
            icon: const Icon(Icons.apple, color: Colors.black, size: 26),
            label: l10n.continueWithApple,
            loading: state.isLoading,
            onPressed: () =>
                ref.read(authControllerProvider.notifier).signInWithApple(),
          ),
          const SizedBox(height: 12),
          _RegisterMethod(
            icon: const Icon(
              Icons.phone_iphone_rounded,
              color: WelcomePage.navy,
              size: 24,
            ),
            label: l10n.continueWithPhone,
            note: l10n.phoneRegistrationSoon,
            loading: false,
            onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(l10n.phoneRegistrationSoon)),
            ),
          ),
        ],
      ),
    );
  }
}

class _RegisterMethod extends StatelessWidget {
  const _RegisterMethod({
    required this.icon,
    required this.label,
    required this.loading,
    required this.onPressed,
    this.note,
  });

  final String? note;
  final Widget icon;
  final String label;
  final bool loading;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => OutlinedButton(
        onPressed: loading ? null : onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: WelcomePage.navy,
          backgroundColor: WelcomePage.cream,
          minimumSize: const Size(double.infinity, 52),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          shape: const StadiumBorder(),
          side: const BorderSide(color: Color(0xFFE5DAD3)),
        ),
        child: Row(children: [
          icon,
          const SizedBox(width: 12),
          Expanded(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(label, textAlign: TextAlign.center),
            if (note != null) ...[
              const SizedBox(height: 4),
              Text(note!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 12)),
            ],
          ])),
          const SizedBox(width: 12),
          if (loading)
            const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: WelcomePage.navy))
          else
            const SizedBox(width: 20),
        ]),
      );
}

class _GoogleMark extends StatelessWidget {
  const _GoogleMark();

  @override
  Widget build(BuildContext context) => const SizedBox(
        width: 26,
        height: 26,
        child: CustomPaint(painter: _GoogleMarkPainter()),
      );
}

class _GoogleMarkPainter extends CustomPainter {
  const _GoogleMarkPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final rect = Rect.fromCircle(center: center, radius: size.width / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5.5;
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
