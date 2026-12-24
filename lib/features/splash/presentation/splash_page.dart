import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/nox_theme.dart';
import '../../../core/widgets/nox_eyes.dart';
import '../../auth/application/auth_controller.dart';
import '../../auth/domain/auth_user.dart';
import '../../onboarding/application/onboarding_providers.dart';

class SplashPage extends ConsumerStatefulWidget {
  const SplashPage({
    super.key,
    this.minimumDisplayDuration = const Duration(milliseconds: 1500),
  });

  final Duration minimumDisplayDuration;

  @override
  ConsumerState<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends ConsumerState<SplashPage> {
  Timer? _navigationTimer;
  bool _displayCompleted = false;
  bool _onboardingCompleted = false;

  @override
  void initState() {
    super.initState();
    ref.listenManual(authControllerProvider, (_, __) => _navigate());
    _continueFromSplash();
  }

  Future<void> _continueFromSplash() async {
    _onboardingCompleted =
        await ref.read(onboardingCompletionStoreProvider).isCompleted();
    if (!mounted) return;
    _navigationTimer = Timer(widget.minimumDisplayDuration, () {
      _displayCompleted = true;
      _navigate();
    });
  }

  void _navigate() {
    if (!mounted || !_displayCompleted) return;
    if (ref.read(authControllerProvider).status == AuthStatus.loading) return;
    context.go(_onboardingCompleted ? '/auth' : '/onboarding');
  }

  @override
  void dispose() {
    _navigationTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: NoxPalette.tomato,
        body: const _Name(),
      ),
    );
  }
}

/// The name grows out of the native launch image, then its promise appears.
class _Name extends StatelessWidget {
  const _Name();

  /// As wide as the native launch image, so nothing jumps.
  static const _launch = 160.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final full = (box.maxWidth - 48).clamp(_launch, 420.0);
        return TweenAnimationBuilder<double>(
            tween: Tween(
                begin: MediaQuery.disableAnimationsOf(context) ? 1 : 0, end: 1),
            duration: const Duration(milliseconds: 900),
            curve: const Interval(.15, 1, curve: Curves.easeInOutCubic),
            builder: (context, t, name) => Stack(children: [
                  Center(
                      child: SizedBox(
                          width: _launch + (full - _launch) * t,
                          height: _launch,
                          child: name)),
                  Positioned(
                      top: box.maxHeight / 2 + full * .2 + 16,
                      left: 24,
                      right: 24,
                      child: Opacity(
                          opacity: ((t - .6) / .4).clamp(0.0, 1.0),
                          child: Text('Önce söz, sonra göz.',
                              textAlign: TextAlign.center,
                              style: NoxType.style(800,
                                  width: 105,
                                  size: 20,
                                  height: 1.2,
                                  color: NoxPalette.ground)))),
                ]),
            child: const NoxEyes.wordmark(semanticsLabel: 'NOX'));
      });
}
