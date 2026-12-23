import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../auth/application/auth_controller.dart';
import '../../onboarding/presentation/widgets/opening_theme.dart';
import '../../splash/presentation/welcome_page.dart';
import '../application/discovery_room_controller.dart';
import '../domain/anonymous_alias.dart';
import '../domain/discovery_session.dart';
import '../domain/discovery_session_repository.dart';

class DiscoveryRoomPage extends ConsumerWidget {
  const DiscoveryRoomPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uid = ref.watch(authControllerProvider).user?.id ?? '';
    final sessions = ref.watch(discoveryRoomProvider(uid));
    return OpeningTheme(
        child: Scaffold(
      appBar: AppBar(
          backgroundColor: WelcomePage.cream,
          foregroundColor: WelcomePage.navy,
          title:
              const Text('Keşif Odası', style: TextStyle(fontFamily: 'serif'))),
      body: Stack(children: [
        const Positioned.fill(child: WelcomeBackground()),
        SafeArea(
            child: RefreshIndicator(
          onRefresh: () async {
            try {
              ref.invalidate(discoveryRoomProvider(uid));
              await ref.read(discoveryRoomProvider(uid).future);
            } catch (_) {
              /* Render the provider error without an unhandled refresh failure. */
            }
          },
          child: ListView(
              padding: const EdgeInsets.all(24),
              physics: const AlwaysScrollableScrollPhysics(),
              children: sessions.when(
                loading: () =>
                    [const Center(child: CircularProgressIndicator())],
                error: (error, __) => [
                  Text(error is DiscoverySessionFailure &&
                          error.code == 'backendUnavailable'
                      ? 'Oturum listeleme için güvenli sunucu bağlantısı gerekiyor.'
                      : 'Oturumlar yüklenemedi.'),
                  TextButton(
                      onPressed: () =>
                          ref.invalidate(discoveryRoomProvider(uid)),
                      child: const Text('Tekrar dene'))
                ],
                data: (items) => items.isEmpty
                    ? [const Text('Henüz keşif oturumu yok.')]
                    : [
                        for (final session in items)
                          Container(
                            key: ValueKey(session.id),
                            margin: const EdgeInsets.only(bottom: 20),
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                                color: WelcomePage.cream,
                                borderRadius: BorderRadius.circular(24),
                                border:
                                    Border.all(color: const Color(0xFFE5DAD3))),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(
                                      anonymousAlias(session.userAUid == uid
                                          ? session.userBUid
                                          : session.userAUid),
                                      style: const TextStyle(
                                          fontFamily: 'serif', fontSize: 24)),
                                  const SizedBox(height: 16),
                                  Text(switch (session.status) {
                                    DiscoverySessionStatus.questions =>
                                      'Üç Soru · ${session.currentQuestionIndex + 1} / 3',
                                    DiscoverySessionStatus.hiddenChat =>
                                      'Gizli Sohbet · 3 / 3',
                                    DiscoverySessionStatus.revealed =>
                                      'Profil açıldı · Gizli Sohbet',
                                    DiscoverySessionStatus.closed =>
                                      'Oturum kapalı'
                                  }),
                                  const SizedBox(height: 20),
                                  if (session.status !=
                                      DiscoverySessionStatus.closed)
                                    FilledButton(
                                        onPressed: () => context.push(
                                            discoverySessionLocation(session)),
                                        child: const Text('Devam Et'))
                                ]),
                          )
                      ],
              )),
        ))
      ]),
    ));
  }
}
