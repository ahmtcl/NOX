import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/theme/nox_theme.dart';
import '../../../core/widgets/nox_emblem.dart';
import '../../../core/widgets/nox_ui.dart';
import '../../auth/application/auth_controller.dart';
import '../../onboarding/presentation/widgets/opening_theme.dart';
import '../../safety/presentation/member_safety_actions.dart';
import '../domain/anonymous_alias.dart';
import '../domain/member_guess.dart';
import '../domain/public_profile.dart';
import '../application/profile_guesses.dart';
import '../../profile/domain/profile_setup_draft.dart';
import 'member_poster.dart';
import 'package:go_router/go_router.dart';
import '../application/profile_reveal_controller.dart';
import '../application/three_questions_controller.dart';
import '../domain/discovery_session.dart';

/// Before the mutual reveal this shows only what discovery already shares:
/// nickname, age, city and answers. Never a name, bio or photo.
class PublicProfileDetailPage extends ConsumerWidget {
  const PublicProfileDetailPage(
      {super.key,
      required this.profile,
      this.matched = false,
      this.name,
      this.canAsk = false});
  final PublicProfile profile;

  /// With a match the answers stay closed until they are guessed.
  final bool matched;

  /// Shown only while the server confirms the mutual reveal.
  final String? name;

  /// Whether an answer can be sent back to an open chat as its next topic.
  final bool canAsk;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final uid = ref.watch(authControllerProvider).user?.id ?? '';
    final other = profile.uid;
    if (uid.isEmpty || uid == other) {
      return OpeningTheme(
          child: Scaffold(
              appBar: AppBar(title: Text(l.discoveryProfile)),
              body: const NoxBackdrop(
                  child: Center(child: Text('Bu profile erişimin yok.')))));
    }
    final pair = [uid, other]..sort();
    final ThreeQuestionsKey key = (
      sessionId: DiscoverySession.idFor(uid, other),
      userAUid: pair[0],
      userBUid: pair[1],
      userUid: uid
    );
    final access = ref.watch(profileRevealProvider(key));
    final GuessKey guessKey = (uid: uid, otherUid: other);
    final picked = matched ? ref.watch(profileGuessesProvider(guessKey)) : null;
    final guesses = {
      if (matched)
        for (final guess in guessesAbout(profile)) guess.question: guess
    };
    final made = picked?.valueOrNull ?? const <String, String>{};
    final left =
        guesses.keys.where((question) => !made.containsKey(question.name));
    final right = guesses.values
        .where((guess) => made[guess.question.name] == guess.answer);
    final muted = Theme.of(context)
        .textTheme
        .bodyMedium
        ?.copyWith(color: NoxPalette.muted);
    return OpeningTheme(
        child: Scaffold(
            appBar: AppBar(title: Text(l.discoveryProfile), actions: [
              MemberSafetyActions(otherUid: other, canEndMatch: matched)
            ]),
            body: NoxBackdrop(
                child: ListView(padding: const EdgeInsets.all(20), children: [
              NoxSlab(
                  tone: noxToneOf(other),
                  radius: BorderRadius.circular(40),
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
                  child: Builder(
                      builder: (context) => Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                SizedBox(
                                    height: matched ? 260 : 380,
                                    child: MemberFace(
                                        uid: other,
                                        avatar: profile.avatar,
                                        text: memberPosterText(l, profile))),
                                const SizedBox(height: 18),
                                Text(
                                    (access.valueOrNull?.revealed == true
                                            ? name
                                            : null) ??
                                        anonymousAlias(other,
                                            turkish: l.isTurkish),
                                    style:
                                        Theme.of(context).textTheme.titleLarge),
                                if (profile.age != null || profile.city != null)
                                  Text([
                                    if (profile.age != null) '${profile.age}',
                                    if (profile.city != null) profile.city!
                                  ].join(' · ')),
                              ]))),
              const SizedBox(height: 12),
              NoxCard(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: Row(children: [
                    NoxIconDisc(
                        access.valueOrNull?.revealed == true
                            ? Icons.lock_open_rounded
                            : Icons.lock_outline_rounded,
                        size: 44),
                    const SizedBox(width: 14),
                    Expanded(
                        child: access.when(
                      loading: () => const LinearProgressIndicator(),
                      error: (_, __) => Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Profil bilgilerine erişilemedi.'),
                            TextButton(
                                onPressed: () =>
                                    ref.invalidate(profileRevealProvider(key)),
                                child: const Text('Tekrar dene'))
                          ]),
                      data: (value) => value.revealed
                          ? Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton(
                                  onPressed: () =>
                                      context.push(photoRevealLocation(key)),
                                  child: const Text('Profili Gör')))
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                  const Text('Profil henüz açılmadı.'),
                                  const SizedBox(height: 2),
                                  Text(
                                      'Adı ve fotoğrafları ikiniz de isteyince görünür.',
                                      style: muted),
                                ]),
                    )),
                  ])),
              if (guesses.isNotEmpty)
                NoxCard(
                    margin: const EdgeInsets.only(bottom: 12),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(l.guessTitle,
                              style: Theme.of(context).textTheme.titleLarge),
                          const SizedBox(height: 4),
                          Text(l.guessProgress(left.length, right.length),
                              style: muted),
                          const SizedBox(height: 12),
                          NoxSteps(
                              done: guesses.length - left.length,
                              total: guesses.length),
                        ])),
              for (final (question, title) in [
                (ProfileQuestion.personality, l.discoveryPersonality),
                (ProfileQuestion.freeEvening, l.discoveryFreeTime),
                (ProfileQuestion.firstDate, l.discoveryDate),
                (ProfileQuestion.conversation, l.discoveryConversation),
                (ProfileQuestion.lifeGoals, l.discoveryLifeGoals),
                (ProfileQuestion.music, l.discoveryMusic),
                (ProfileQuestion.travel, l.discoveryTravel),
                (ProfileQuestion.connection, l.discoveryConnection),
              ])
                if (publicAnswers(profile)[question] case final answers?
                    when answers.isNotEmpty)
                  if (guesses[question] case final guess?
                      when !made.containsKey(question.name))
                    _ClosedAnswer(
                        guess: guess,
                        tone: noxToneOf(other),
                        onPick: picked?.hasValue != true
                            ? null
                            : (option) => ref
                                .read(profileGuessesProvider(guessKey).notifier)
                                .guess(question.name, option))
                  else
                    NoxCard(
                        margin: const EdgeInsets.only(bottom: 12),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(title,
                                  style:
                                      Theme.of(context).textTheme.titleSmall),
                              if (guesses[question] case final guess?)
                                Text(
                                    made[question.name] == guess.answer
                                        ? l.guessRight
                                        : l.guessWrong,
                                    style: const TextStyle(
                                        color: NoxPalette.lime)),
                              const SizedBox(height: 10),
                              NoxTags(answers.map(l.profileOption)),
                              if (canAsk)
                                Align(
                                    alignment: Alignment.centerLeft,
                                    child: TextButton.icon(
                                        onPressed: () => Navigator.pop(
                                            context,
                                            l.guessTopic(
                                                guesses[question]?.answer ??
                                                    answers.first)),
                                        icon: const Icon(
                                            Icons.chat_bubble_outline_rounded),
                                        label: Text(l.guessAsk))),
                            ])),
            ]))));
  }
}

/// An answer that opens once the member has guessed, rightly or not.
class _ClosedAnswer extends StatelessWidget {
  const _ClosedAnswer(
      {required this.guess, required this.tone, required this.onPick});
  final MemberGuess guess;
  final NoxTone tone;
  final ValueChanged<String>? onPick;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: NoxSlab(
            tone: tone,
            radius: BorderRadius.circular(NoxRadius.card),
            padding: const EdgeInsets.all(18),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(l.guessQuestion(guess.question.name),
                  style: NoxType.style(800,
                      size: 18, height: 1.2, color: tone.ink)),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final option in guess.options)
                  FilledButton(
                      style: FilledButton.styleFrom(
                          minimumSize: const Size(48, 48),
                          padding: const EdgeInsets.symmetric(horizontal: 15),
                          backgroundColor: tone.ink,
                          foregroundColor: tone.slab,
                          textStyle: NoxType.style(700, size: 15)),
                      onPressed: onPick == null ? null : () => onPick!(option),
                      child: Text(l.profileOption(option)))
              ]),
            ])));
  }
}
