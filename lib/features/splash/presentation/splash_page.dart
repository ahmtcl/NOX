import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../auth/application/auth_controller.dart';
import '../../auth/domain/auth_user.dart';
import '../../onboarding/application/onboarding_providers.dart';
import 'welcome_page.dart';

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
        backgroundColor: WelcomePage.cream,
        body: Stack(
          fit: StackFit.expand,
          children: [
            const WelcomeBackground(),
            Center(
              child: FractionallySizedBox(
                widthFactor: .72,
                child: Image.asset(
                  'assets/branding/nox_brand_overlay.png',
                  fit: BoxFit.contain,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
