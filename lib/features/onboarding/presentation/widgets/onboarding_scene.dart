import 'package:flutter/material.dart';

import '../../../../core/theme/nox_theme.dart';
import '../../../../core/widgets/nox_eyes.dart';
import '../../../../core/widgets/nox_poster.dart';
import '../../../../core/widgets/nox_ui.dart';

/// One picture per introduction slide, built from the app's own parts.
class OnboardingScene extends StatelessWidget {
  const OnboardingScene({super.key, required this.index});
  final int index;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
      child: MediaQuery.withNoTextScaling(
          child: ClipRRect(
              borderRadius: BorderRadius.circular(40),
              child: switch (index) {
                0 => const _Scene(NoxTone.lilac,
                    NoxPoster('Önce söz, sonra göz.', tone: NoxTone.lilac)),
                1 => const _Talk(),
                2 => const _Scene(
                    NoxTone.tomato, NoxEyes(before: 'g', after: 'z')),
                _ => const _Path(),
              })));
}

class _Scene extends StatelessWidget {
  const _Scene(this.tone, this.child);
  final NoxTone tone;
  final Widget child;
  @override
  Widget build(BuildContext context) => ColoredBox(
      color: tone.slab,
      child: Padding(
          padding: const EdgeInsets.all(24),
          child: SizedBox.expand(child: child)));
}

/// Two people talking, one from each edge.
class _Talk extends StatelessWidget {
  const _Talk();
  @override
  Widget build(BuildContext context) => ColoredBox(
      color: NoxPalette.card,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (text, tone, own) in const [
          ('Gece mi, sabah mı?', NoxTone.tomato, false),
          ('Gece.', NoxTone.lilac, true),
          ('Biliyordum!', NoxTone.tomato, false),
        ])
          Expanded(
              child: Padding(
                  padding: EdgeInsets.only(
                      top: 12, left: own ? 90 : 0, right: own ? 0 : 60),
                  child: Container(
                      padding: const EdgeInsets.fromLTRB(22, 14, 22, 14),
                      decoration: BoxDecoration(
                          color: tone.slab,
                          borderRadius: own
                              ? const BorderRadius.horizontal(
                                  left: Radius.circular(26))
                              : const BorderRadius.horizontal(
                                  right: Radius.circular(26))),
                      child: NoxPoster(text,
                          alignment: Alignment.centerLeft,
                          tone: NoxTone(tone.slab, tone.ink, tone.ink))))),
        const SizedBox(height: 12),
      ]));
}

/// Three questions, the hidden chat, the reveal.
class _Path extends StatelessWidget {
  const _Path();
  @override
  Widget build(BuildContext context) => const _Scene(
      NoxTone.forest,
      Column(children: [
        Expanded(
            child: NoxPoster('Üç soru. Bir sohbet. Bir yüz.',
                tone: NoxTone.forest)),
        SizedBox(height: 18),
        NoxSteps(done: 4, total: 5),
      ]));
}
