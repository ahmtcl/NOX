import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../auth/application/auth_controller.dart';
import '../../onboarding/presentation/widgets/opening_theme.dart';
import '../../splash/presentation/welcome_page.dart';
import '../../safety/presentation/member_safety_actions.dart';
import '../application/profile_reveal_controller.dart';
import '../application/three_questions_controller.dart';
import '../domain/discovery_session.dart';

class PhotoRevealPage extends ConsumerWidget {
  const PhotoRevealPage(
      {super.key,
      required this.sessionId,
      required this.userAUid,
      required this.userBUid});
  final String sessionId, userAUid, userBUid;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThreeQuestionsKey key = (
      sessionId: sessionId,
      userAUid: userAUid,
      userBUid: userBUid,
      userUid: ref.watch(authControllerProvider).user?.id ?? ''
    );
    final live = ref.watch(revealSessionProvider(key));
    // Remove loaded identity on closure, block/permission failure or logout.
    final denied = live.hasError ||
        (live.hasValue &&
            live.valueOrNull?.status != DiscoverySessionStatus.revealed);
    final value = ref.watch(revealedProfileProvider(key));
    return OpeningTheme(
        child: Scaffold(
            appBar: AppBar(
                title: const Text('Profil Açıldı',
                    style: TextStyle(fontFamily: 'serif')),
                backgroundColor: WelcomePage.cream,
                foregroundColor: WelcomePage.navy,
                actions: [
                  MemberSafetyActions(
                      otherUid: key.userUid == userAUid ? userBUid : userAUid,
                      canEndMatch: true)
                ]),
            body: Stack(children: [
              const Positioned.fill(child: WelcomeBackground()),
              SafeArea(
                  child: SingleChildScrollView(
                      padding: const EdgeInsets.all(24),
                      child: denied
                          ? const Text('Bu profile erişimin yok.')
                          : value.when(
                              loading: () => const Center(
                                  child: CircularProgressIndicator()),
                              error: (_, __) => Column(children: [
                                const Text('Profil açılamadı.'),
                                TextButton(
                                    onPressed: () => ref.invalidate(
                                        revealedProfileProvider(key)),
                                    child: const Text('Tekrar dene'))
                              ]),
                              data: (data) => Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    ClipRRect(
                                        borderRadius: BorderRadius.circular(28),
                                        child: AspectRatio(
                                            aspectRatio: 3 / 4,
                                            child: data.photos.isEmpty
                                                ? const ColoredBox(
                                                    color: WelcomePage.cream,
                                                    child: Center(
                                                        child: Text(
                                                            'Fotoğraf eklenmemiş.')))
                                                : PageView(children: [
                                                    for (final photo
                                                        in data.photos)
                                                      Image.memory(photo,
                                                          fit: BoxFit.cover,
                                                          cacheWidth: 1024,
                                                          errorBuilder: (_, __,
                                                                  ___) =>
                                                              const Center(
                                                                  child: Text(
                                                                      'Fotoğraf açılamadı.')))
                                                  ]))),
                                    const SizedBox(height: 24),
                                    if (data.profile.displayName != null)
                                      Text(
                                          [
                                            data.profile.displayName!,
                                            if (data.profile.age != null)
                                              '${data.profile.age}'
                                          ].join(', '),
                                          style: const TextStyle(
                                              fontFamily: 'serif',
                                              fontSize: 28,
                                              color: WelcomePage.navy)),
                                    if (data.profile.city != null)
                                      Text(data.profile.city!),
                                    if (data.profile.bio != null)
                                      Padding(
                                          padding:
                                              const EdgeInsets.only(top: 16),
                                          child: Text(data.profile.bio!)),
                                    const SizedBox(height: 28),
                                    FilledButton(
                                        onPressed: () {
                                          if (context.canPop()) {
                                            context.pop();
                                          } else {
                                            context.go(Uri(
                                                path:
                                                    '/discovery/sessions/$sessionId/hidden-chat',
                                                queryParameters: {
                                                  'userA': userAUid,
                                                  'userB': userBUid
                                                }).toString());
                                          }
                                        },
                                        child: const Text('Sohbete Devam Et')),
                                  ]),
                            )))
            ])));
  }
}
