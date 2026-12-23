import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/localization/app_localizations.dart';
import '../../auth/application/auth_controller.dart';
import '../../safety/presentation/member_safety_actions.dart';
import '../domain/anonymous_alias.dart';
import '../domain/public_profile.dart';
import 'package:go_router/go_router.dart';
import '../application/profile_reveal_controller.dart';
import '../application/three_questions_controller.dart';
import '../domain/discovery_session.dart';

/// Before the mutual reveal this shows only what discovery already shares:
/// nickname, age, city and answers. Never a name, bio or photo.
class PublicProfileDetailPage extends ConsumerWidget {
  const PublicProfileDetailPage({super.key, required this.profile});
  final PublicProfile profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final uid = ref.watch(authControllerProvider).user?.id ?? '';
    final other = profile.uid;
    if (uid.isEmpty || uid == other) {
      return Scaffold(
          appBar: AppBar(title: Text(l.discoveryProfile)),
          body: const Center(child: Text('Bu profile erişimin yok.')));
    }
    final pair = [uid, other]..sort();
    final ThreeQuestionsKey key = (
      sessionId: DiscoverySession.idFor(uid, other),
      userAUid: pair[0],
      userBUid: pair[1],
      userUid: uid
    );
    final access = ref.watch(profileRevealProvider(key));
    return Scaffold(
        appBar: AppBar(
            title: Text(l.discoveryProfile),
            actions: [MemberSafetyActions(otherUid: other)]),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          Text(anonymousAlias(other, turkish: l.isTurkish),
              style: Theme.of(context).textTheme.headlineSmall),
          if (profile.age != null || profile.city != null)
            Text([
              if (profile.age != null) '${profile.age}',
              if (profile.city != null) profile.city!
            ].join(' · ')),
          const SizedBox(height: 16),
          ...access.when(
            loading: () => [const Center(child: CircularProgressIndicator())],
            error: (_, __) => [
              const Text('Profil bilgilerine erişilemedi.'),
              TextButton(
                  onPressed: () => ref.invalidate(profileRevealProvider(key)),
                  child: const Text('Tekrar dene'))
            ],
            data: (value) => value.revealed
                ? [
                    TextButton(
                        onPressed: () => context.push(photoRevealLocation(key)),
                        child: const Text('Profili Gör'))
                  ]
                : [const Text('Profil henüz açılmadı.')],
          ),
          const SizedBox(height: 16),
          for (final (title, answers) in [
            (l.discoveryPersonality, profile.personalityTraits),
            (l.discoveryFreeTime, profile.freeTimePreferences),
            (l.discoveryDate, profile.datePreferences),
            (l.discoveryConversation, profile.conversationStyles),
            (l.discoveryLifeGoals, profile.lifeGoals),
            (l.discoveryMusic, profile.musicPreferences),
            (l.discoveryTravel, profile.travelStyles),
            (l.discoveryConnection, profile.connectionValues),
          ])
            if (answers != null && answers.isNotEmpty)
              Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title,
                            style: Theme.of(context).textTheme.titleSmall),
                        const SizedBox(height: 4),
                        Text(answers.map(l.profileOption).join(' · ')),
                      ])),
        ]));
  }
}
