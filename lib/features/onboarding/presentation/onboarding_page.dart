import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../core/theme/nox_theme.dart';
import '../application/onboarding_providers.dart';
import '../../splash/presentation/welcome_page.dart';
import 'widgets/opening_theme.dart';

class OnboardingPage extends ConsumerStatefulWidget {
  const OnboardingPage({super.key});

  @override
  ConsumerState<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends ConsumerState<OnboardingPage> {
  static const _pageCount = 4;
  final _controller = PageController();
  int _page = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _complete() async {
    await ref.read(onboardingCompletionStoreProvider).markCompleted();
    if (mounted) context.go('/auth');
  }

  void _next() {
    if (_page == _pageCount - 1) {
      _complete();
      return;
    }
    _controller.nextPage(
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return OpeningTheme(
        child: Scaffold(
      body: Stack(
        children: [
          const Positioned.fill(child: WelcomeBackground()),
          SafeArea(
            child: Column(
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: Semantics(
                    button: true,
                    label: l10n.skip,
                    child: TextButton(
                      onPressed: _complete,
                      child: Text(l10n.skip),
                    ),
                  ),
                ),
                Expanded(
                  child: PageView.builder(
                    controller: _controller,
                    itemCount: _pageCount,
                    onPageChanged: (page) => setState(() => _page = page),
                    itemBuilder: (context, index) =>
                        _OnboardingSlide(index: index),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                  child: Column(
                    children: [
                      if (_page != 0)
                        TextButton(
                          onPressed: () => _controller.previousPage(
                            duration: const Duration(milliseconds: 260),
                            curve: Curves.easeOutCubic,
                          ),
                          child: Text(l10n.back),
                        ),
                      _PageIndicator(
                        current: _page,
                        count: _pageCount,
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: Semantics(
                          button: true,
                          label: _page == _pageCount - 1
                              ? l10n.startNox
                              : l10n.next,
                          child: FilledButton(
                            onPressed: _next,
                            style: FilledButton.styleFrom(
                              backgroundColor: WelcomePage.navy,
                              foregroundColor: Colors.white,
                              minimumSize: const Size(0, 52),
                            ),
                            child: Text(
                              _page == _pageCount - 1
                                  ? l10n.startNox
                                  : l10n.next,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ));
  }
}

class _OnboardingSlide extends StatelessWidget {
  const _OnboardingSlide({required this.index});

  final int index;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
          child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const SizedBox(height: 24),
            SizedBox(
                height: 160,
                child: Image.asset('assets/branding/nox_brand_overlay.png',
                    fit: BoxFit.contain)),
            const SizedBox(height: 28),
            Text(
              l10n.onboardingTitle(index),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    fontFamily: NoxTypography.editorial,
                    fontWeight: FontWeight.w400,
                    color: WelcomePage.navy,
                  ),
            ),
            const SizedBox(height: 14),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Text(
                l10n.onboardingBody(index),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: WelcomePage.navy,
                      height: 1.45,
                    ),
              ),
            ),
          ],
        ),
      )),
    );
  }
}

class _PageIndicator extends StatelessWidget {
  const _PageIndicator({required this.current, required this.count});

  final int current;
  final int count;

  @override
  Widget build(BuildContext context) => Semantics(
        label: '${current + 1} / $count',
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(
            count,
            (index) => AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: index == current ? 22 : 6,
              height: 6,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                color: index == current
                    ? WelcomePage.navy
                    : WelcomePage.navy.withValues(alpha: .18),
              ),
            ),
          ),
        ),
      );
}
