import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/theme/nox_theme.dart';
import '../../../core/widgets/nox_emblem.dart';
import '../../../core/widgets/nox_ui.dart';
import '../../auth/application/auth_controller.dart';
import '../../onboarding/presentation/widgets/opening_theme.dart';
import '../application/discovery_room_controller.dart';
import '../application/discovery_controller.dart';
import '../domain/discovery_session.dart';
import '../domain/discovery_session_repository.dart';
import '../../inbox/application/inbox_controller.dart';
import '../../inbox/data/inbox_repository.dart';
import '../../inbox/presentation/unread_mark.dart';
import '../../interest/application/incoming_interests_controller.dart';
import '../../interest/application/interest_controller.dart';
import '../../notifications/presentation/notify_card.dart';
import 'interest_windows.dart';

class DiscoveryRoomPage extends ConsumerWidget {
  const DiscoveryRoomPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uid = ref.watch(authControllerProvider).user?.id ?? '';
    final sessions = ref.watch(discoveryRoomProvider(uid));
    final inbox = ref.watch(inboxProvider).valueOrNull ?? const {};
    DateTime last(DiscoverySession s) => inbox[s.id]?.at ?? s.updatedAt;
    return OpeningTheme(
        child: Scaffold(
      appBar: AppBar(title: const Text('Sohbet Odası')),
      body: NoxBackdrop(
          child: RefreshIndicator(
        onRefresh: () async {
          try {
            ref.invalidate(incomingInterestSummaryProvider(uid));
            ref.invalidate(incomingInterestsControllerProvider);
            ref.invalidate(discoveryRoomProvider(uid));
            await ref.read(discoveryRoomProvider(uid).future);
          } catch (_) {
            /* Render the provider error without an unhandled refresh failure. */
          }
        },
        child: ListView(
            padding: const EdgeInsets.only(top: 8),
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              const InterestWindows(),
              ...sessions.when(
                loading: () =>
                    [const Center(child: CircularProgressIndicator())],
                error: (error, __) => [
                  NoxStatus(
                      icon: Icons.cloud_off_rounded,
                      title: error is DiscoverySessionFailure &&
                              error.code == 'backendUnavailable'
                          ? 'Oturum listeleme için güvenli sunucu bağlantısı gerekiyor.'
                          : 'Oturumlar yüklenemedi.',
                      actionLabel: 'Tekrar dene',
                      onAction: () =>
                          ref.invalidate(discoveryRoomProvider(uid))),
                ],
                data: (items) => items.isEmpty
                    ? [
                        const NoxStatus(
                            icon: Icons.forum_outlined,
                            title: 'Henüz keşif oturumu yok.',
                            body:
                                'Bir eşleşmenle keşfe başladığında sohbetin burada görünür.')
                      ]
                    : [
                        const NotifyCard(),
                        NoxStack(slabs: [
                          for (final session in [
                            ...items
                          ]..sort((a, b) => last(b).compareTo(last(a))))
                            (
                              session.status == DiscoverySessionStatus.closed
                                  ? _closedTone
                                  : noxToneOf(_other(session, uid)),
                              _SessionCard(
                                  key: ValueKey(session.id),
                                  session: session,
                                  entry: inbox[session.id],
                                  uid: uid)
                            )
                        ])
                      ],
              )
            ]),
      )),
    ));
  }
}

const _closedTone = NoxTone(NoxPalette.raised, Colors.white, Colors.white);

String _other(DiscoverySession session, String uid) =>
    session.userAUid == uid ? session.userBUid : session.userAUid;

class _SessionCard extends ConsumerWidget {
  const _SessionCard(
      {super.key, required this.session, required this.uid, this.entry});
  final InboxEntry? entry;
  final DiscoverySession session;
  final String uid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final other = _other(session, uid);
    final closed = session.status == DiscoverySessionStatus.closed;
    final l = AppLocalizations.of(context);
    final entry = closed ? null : this.entry;
    final fresh = (entry?.unread ?? 0) > 0;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(
            child: Text(
                switch (session.status) {
                  DiscoverySessionStatus.questions =>
                    'Üç Soru · ${session.currentQuestionIndex + 1} / 3',
                  DiscoverySessionStatus.hiddenChat => 'Gizli Sohbet · 3 / 3',
                  DiscoverySessionStatus.revealed =>
                    'Profil açıldı · Gizli Sohbet',
                  DiscoverySessionStatus.closed => 'Oturum kapalı'
                },
                style: Theme.of(context).textTheme.titleSmall)),
        if (entry != null) ...[
          const SizedBox(width: 8),
          Text(l.shortTime(entry.at),
              style: Theme.of(context).textTheme.titleSmall),
          if (fresh) ...[
            const SizedBox(width: 8),
            Semantics(
                label: l.unreadNews(entry.unread),
                excludeSemantics: true,
                child: UnreadMark(entry.unread)),
          ],
        ]
      ]),
      const SizedBox(height: 4),
      NoxTitle(watchMemberName(ref, other)),
      if (entry != null) ...[
        const SizedBox(height: 8),
        Text(l.chatLine(entry),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: NoxType.style(fresh ? 800 : 500,
                size: 16, height: 1.35, color: noxToneOf(other).ink)),
        const SizedBox(height: 4),
        Text(entry.turn ? l.chatTurn : l.chatWaiting,
            style: Theme.of(context).textTheme.titleSmall),
      ],
      if (!closed) ...[
        const SizedBox(height: 16),
        // Three questions, the hidden chat, then the reveal.
        NoxSteps(
            total: 5,
            color: noxToneOf(other).ink,
            done: switch (session.status) {
              DiscoverySessionStatus.questions => session.currentQuestionIndex,
              DiscoverySessionStatus.hiddenChat => 4,
              _ => 5,
            }),
        const SizedBox(height: 16),
        FilledButton(
            onPressed: () => context.push(discoverySessionLocation(session)),
            child: const Text('Devam Et')),
      ],
    ]);
  }
}
