import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/nox_theme.dart';
import '../../../core/widgets/nox_eyes.dart';
import '../../../core/widgets/nox_poster.dart';
import '../../onboarding/presentation/widgets/opening_theme.dart';

/// "Önce söz, sonra göz.": words on top, eyes below.
class WelcomePage extends StatelessWidget {
  const WelcomePage({super.key});

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: OpeningTheme(
          child: Scaffold(body: LayoutBuilder(builder: (context, box) {
        final actions = SafeArea(
            top: false,
            child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text('Gerçek bağlantılar daha derinde başlar.',
                          style:
                              TextStyle(color: NoxPalette.muted, fontSize: 16)),
                      const SizedBox(height: 16),
                      FilledButton(
                          onPressed: () => context.go('/auth/register'),
                          child: const Text('Hesap Oluştur',
                              textAlign: TextAlign.center)),
                      const SizedBox(height: 4),
                      TextButton(
                          onPressed: () => context.go('/auth/login'),
                          child: const Text('Giriş Yap')),
                    ])));
        // Short screens and large text scroll instead of squeezing.
        if (box.maxHeight < 560 ||
            MediaQuery.textScalerOf(context).scale(10) > 14) {
          return ListView(padding: EdgeInsets.zero, children: [
            const SizedBox(height: 360, child: _Motto()),
            actions,
          ]);
        }
        return Column(children: [const Expanded(child: _Motto()), actions]);
      }))));
}

class _Motto extends StatelessWidget {
  const _Motto();

  @override
  Widget build(BuildContext context) => Semantics(
      label: 'NOX. Önce söz, sonra göz.',
      excludeSemantics: true,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Expanded(
            child: ColoredBox(
                color: NoxPalette.lilac,
                child: SafeArea(
                    bottom: false,
                    child: Padding(
                        padding: EdgeInsets.fromLTRB(20, 16, 20, 20),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    _Line('Önce'),
                                    SizedBox(
                                        width: 104,
                                        height: 42,
                                        child: NoxEyes.wordmark()),
                                  ]),
                              SizedBox(height: 6),
                              Expanded(
                                  child: NoxPoster('söz',
                                      alignment: Alignment.bottomLeft,
                                      tone: NoxTone(NoxPalette.lilac,
                                          NoxPalette.ground, Colors.white))),
                            ]))))),
        Expanded(
            child: Container(
                decoration: const BoxDecoration(
                    color: NoxPalette.tomato,
                    borderRadius:
                        BorderRadius.vertical(bottom: Radius.circular(40))),
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
                child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _Line('Sonra', color: Colors.white),
                      Expanded(
                          child: SizedBox(
                              width: double.infinity,
                              child: NoxEyes(before: 'g', after: 'z'))),
                    ]))),
      ]));
}

class _Line extends StatelessWidget {
  const _Line(this.text, {this.color = NoxPalette.ground});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Text(text,
      textScaler: TextScaler.noScaling,
      style:
          NoxType.style(900, width: 112, size: 40, height: 1.05, color: color));
}
