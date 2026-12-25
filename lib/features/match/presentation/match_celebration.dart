import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../core/theme/nox_theme.dart';
import '../../../core/widgets/nox_avatar.dart';
import '../../../core/widgets/nox_emblem.dart';
import '../../onboarding/presentation/widgets/opening_theme.dart';

/// Full-screen moment for a new match, in the other person's colour. Still no
/// photo, only their figure.
class MatchCelebration extends StatelessWidget {
  const MatchCelebration(
      {super.key,
      required this.otherUid,
      required this.name,
      this.avatar,
      this.guessedFirst = false,
      required this.onViewMatches});
  final String otherUid, name;
  final String? avatar;
  final bool guessedFirst;
  final VoidCallback onViewMatches;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final tone = noxToneOf(otherUid);
    void close() => Navigator.of(context).pop();
    return OpeningTheme(
        child: Theme(
            data: NoxTheme.on(tone),
            child: Dialog.fullscreen(
                backgroundColor: tone.slab,
                child: AnnotatedRegion<SystemUiOverlayStyle>(
                    value: ThemeData.estimateBrightnessForColor(tone.slab) ==
                            Brightness.dark
                        ? SystemUiOverlayStyle.light
                        : SystemUiOverlayStyle.dark,
                    child: SafeArea(
                        child: LayoutBuilder(
                            builder: (context, box) => SingleChildScrollView(
                                child: ConstrainedBox(
                                    constraints: BoxConstraints(
                                        minHeight: box.maxHeight),
                                    child: Padding(
                                        padding: const EdgeInsets.all(20),
                                        child: Column(
                                            mainAxisAlignment:
                                                MainAxisAlignment.spaceBetween,
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              Align(
                                                  alignment:
                                                      Alignment.centerLeft,
                                                  child: _Arrival(
                                                      child: SizedBox.square(
                                                          dimension: 180,
                                                          child: NoxAvatar(
                                                              uid: otherUid,
                                                              avatar:
                                                                  avatar)))),
                                              Padding(
                                                  padding: const EdgeInsets
                                                      .symmetric(vertical: 28),
                                                  child: Column(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .stretch,
                                                      children: [
                                                        FittedBox(
                                                            fit: BoxFit
                                                                .scaleDown,
                                                            alignment: Alignment
                                                                .centerLeft,
                                                            child: Text(
                                                                l
                                                                    .matchFeedbackTitle,
                                                                style: NoxType.display(
                                                                    84,
                                                                    width: 75,
                                                                    color: tone
                                                                        .punch))),
                                                        const SizedBox(
                                                            height: 8),
                                                        Text(name,
                                                            style: Theme.of(
                                                                    context)
                                                                .textTheme
                                                                .headlineMedium),
                                                        const SizedBox(
                                                            height: 10),
                                                        if (guessedFirst) ...[
                                                          Text(
                                                              l.guessedYouFirst,
                                                              style: NoxType.style(
                                                                  800,
                                                                  size: 17,
                                                                  height: 1.4,
                                                                  color: tone
                                                                      .punch)),
                                                          const SizedBox(
                                                              height: 6),
                                                        ],
                                                        Text(
                                                            l.matchFeedbackBody,
                                                            style:
                                                                const TextStyle(
                                                                    fontSize:
                                                                        17,
                                                                    height:
                                                                        1.4)),
                                                      ])),
                                              Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment
                                                          .stretch,
                                                  children: [
                                                    FilledButton(
                                                        onPressed: () {
                                                          close();
                                                          onViewMatches();
                                                        },
                                                        child: Text(l
                                                            .matchFeedbackViewMatches)),
                                                    const SizedBox(height: 6),
                                                    TextButton(
                                                        onPressed: close,
                                                        child: Text(l
                                                            .matchFeedbackContinue)),
                                                  ]),
                                            ]))))))))));
  }
}

class _Arrival extends StatelessWidget {
  const _Arrival({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
      tween: Tween(begin: .8, end: 1),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 420),
      curve: Curves.easeOutBack,
      builder: (_, scale, child) => Transform.scale(scale: scale, child: child),
      child: child);
}
