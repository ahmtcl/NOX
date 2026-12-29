import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/widgets/nox_verified.dart';
import '../../../core/theme/nox_theme.dart';
import '../../../core/widgets/nox_emblem.dart';
import '../../../core/widgets/nox_ui.dart';
import '../../auth/application/auth_controller.dart';
import '../../onboarding/presentation/widgets/opening_theme.dart';
import '../../safety/presentation/member_safety_actions.dart';
import '../domain/public_profile.dart';
import 'member_poster.dart';
import 'package:go_router/go_router.dart';
import '../application/profile_reveal_controller.dart';
import '../data/profile_reveal_api.dart';
import '../application/three_questions_controller.dart';
import '../domain/discovery_session.dart';

/// Everything a member shares except photos, which wait for the mutual reveal.
/// The server adds the bio and two more answers once the two have matched.
class PublicProfileDetailPage extends ConsumerWidget {
  const PublicProfileDetailPage(
      {super.key,
      required this.profile,
      this.matched = false,
      this.canAsk = false});
  final PublicProfile profile;
  final bool matched;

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
    final bio = matched ? profile.bio?.trim() ?? '' : '';
    final muted = Theme.of(context)
        .textTheme
        .bodyMedium
        ?.copyWith(color: NoxPalette.muted);
    final closed =
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Fotoğraflar kapalı.'),
      const SizedBox(height: 2),
      Text(
          matched
              ? 'İkiniz de onaylayınca açılır.'
              : 'Eşleşip ikiniz de onaylayınca açılır.',
          style: muted),
    ]);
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
                                NoxName(profile.nameOr(l.isTurkish),
                                    verified: profile.verified,
                                    style:
                                        Theme.of(context).textTheme.titleLarge),
                                if (profile.age != null ||
                                    profile.placeOr(l.isTurkish) != null)
                                  Text([
                                    if (profile.age != null) '${profile.age}',
                                    if (profile.placeOr(l.isTurkish)
                                        case final place?)
                                      place
                                  ].join(' · ')),
                                if (profile.verified) Text(l.verifiedMeaning),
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
                      // The server answers only once the hidden chat is open.
                      error: (error, _) => error is ProfileRevealFailure &&
                              error.code == 'accessDenied'
                          ? closed
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                  const Text('Profil bilgilerine erişilemedi.'),
                                  TextButton(
                                      onPressed: () => ref.invalidate(
                                          profileRevealProvider(key)),
                                      child: const Text('Tekrar dene'))
                                ]),
                      data: (value) => value.revealed
                          ? Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton(
                                  onPressed: () =>
                                      context.push(photoRevealLocation(key)),
                                  child: const Text('Fotoğrafları Gör')))
                          : closed,
                    )),
                  ])),
              if (bio.isNotEmpty)
                NoxCard(
                    margin: const EdgeInsets.only(bottom: 12),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(l.discoveryAbout,
                              style: Theme.of(context).textTheme.titleSmall),
                          const SizedBox(height: 8),
                          Text(bio,
                              style:
                                  const TextStyle(fontSize: 16, height: 1.45)),
                        ])),
              for (final (title, answers) in [
                (l.discoveryPersonality, profile.personalityTraits),
                (l.discoveryAttraction, profile.attractionPreferences),
                (l.discoveryFreeTime, profile.freeTimePreferences),
                (l.discoveryWeekend, profile.weekendStyles),
                (l.discoveryDate, profile.datePreferences),
                (l.discoveryConversation, profile.conversationStyles),
                (l.discoveryLifeGoals, profile.lifeGoals),
                (l.discoveryMusic, profile.musicPreferences),
                (l.discoveryTravel, profile.travelStyles),
                (l.discoveryConnection, profile.connectionValues),
              ])
                if (answers != null && answers.isNotEmpty)
                  NoxCard(
                      margin: const EdgeInsets.only(bottom: 12),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(title,
                                style: Theme.of(context).textTheme.titleSmall),
                            const SizedBox(height: 10),
                            NoxTags(answers.map(l.profileOption)),
                            if (canAsk)
                              Align(
                                  alignment: Alignment.centerLeft,
                                  child: TextButton.icon(
                                      onPressed: () => Navigator.pop(
                                          context, l.guessTopic(answers.first)),
                                      icon: const Icon(
                                          Icons.chat_bubble_outline_rounded),
                                      label: Text(l.guessAsk))),
                          ])),
            ]))));
  }
}
