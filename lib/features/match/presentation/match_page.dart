import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/nox_theme.dart';
import '../../../core/widgets/nox_verified.dart';
import '../../../core/widgets/nox_emblem.dart';
import '../../../core/widgets/nox_ui.dart';
import '../../../core/localization/app_localizations.dart';
import '../../onboarding/presentation/widgets/opening_theme.dart';
import '../../discovery/data/profile_reveal_api.dart';
import 'match_identity.dart';
import '../../auth/application/auth_controller.dart';
import '../../discovery/application/profile_reveal_controller.dart';
import '../../discovery/domain/discovery_session.dart';
import '../../discovery/application/discovery_controller.dart';
import '../../discovery/domain/public_profile.dart';
import '../../discovery/presentation/public_profile_detail_page.dart';
import '../../discovery/application/three_questions_controller.dart';
import '../../discovery/application/discovery_room_controller.dart';
import '../../inbox/application/inbox_controller.dart';
import '../../inbox/presentation/unread_mark.dart';
import '../../notifications/presentation/notify_card.dart';
import '../application/match_controller.dart';
import '../domain/match.dart';

final matchProfilesProvider = FutureProvider.autoDispose
    .family<Map<String, PublicProfile>, List<NoxMatch>>((ref, matches) {
  final uid = ref.watch(authControllerProvider).user?.id;
  final profileIds = {
    for (final match in matches)
      if (uid != null) _otherUserId(match, uid),
  };
  return ref
      .read(discoveryRepositoryProvider)
      .getPublicProfilesByIds(profileIds);
});

String _otherUserId(NoxMatch match, String currentUid) =>
    match.userAUid == currentUid ? match.userBUid : match.userAUid;

class MatchPage extends ConsumerWidget {
  const MatchPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final state = ref.watch(matchControllerProvider);
    return OpeningTheme(
        child: Scaffold(
      appBar: AppBar(title: Text(l.matchesTitle)),
      body: NoxBackdrop(
          child: state.when(
        skipLoadingOnRefresh: false,
        skipLoadingOnReload: false,
        loading: () => _Loading(label: l.matchesLoading),
        error: (_, __) => _Message(
          title: l.matchesUnavailable,
          actionLabel: l.matchesRetry,
          onPressed: () => ref.read(matchControllerProvider.notifier).retry(),
        ),
        data: (matches) => matches.isEmpty
            ? const _EmptyMessage()
            : _Profiles(matches: matches),
      )),
    ));
  }
}

class _Profiles extends ConsumerWidget {
  const _Profiles({required this.matches});
  final List<NoxMatch> matches;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final profiles = ref.watch(matchProfilesProvider(matches));
    return profiles.when(
      loading: () => const _CardSkeleton(),
      error: (_, __) => _Message(
        title: l.matchesUnavailable,
        actionLabel: l.matchesRetry,
        onPressed: () => ref.invalidate(matchProfilesProvider(matches)),
      ),
      data: (byUid) {
        final currentUid = ref.watch(authControllerProvider).user?.id;
        final orderedProfiles = [
          for (final match in matches)
            if (currentUid != null)
              if (byUid[_otherUserId(match, currentUid)] case final profile?)
                profile,
        ];
        final matchesByOtherUid = {
          for (final match in matches)
            if (currentUid != null) _otherUserId(match, currentUid): match,
        };
        return orderedProfiles.isEmpty
            ? const _EmptyMessage()
            : _MatchList(
                profiles: orderedProfiles,
                matchesByOtherUid: matchesByOtherUid,
                currentUid: currentUid!,
              );
      },
    );
  }
}

class _EmptyMessage extends StatelessWidget {
  const _EmptyMessage();

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return _Message(
      title: l.matchesEmptyTitle,
      body: l.matchesEmptyBody,
      actionLabel: l.matchesContinueDiscovering,
      onPressed: () => context.go('/home'),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 16),
          Text(label),
        ]),
      );
}

class _MatchList extends StatelessWidget {
  const _MatchList({
    required this.profiles,
    required this.matchesByOtherUid,
    required this.currentUid,
  });
  final List<PublicProfile> profiles;
  final Map<String, NoxMatch> matchesByOtherUid;
  final String currentUid;

  @override
  Widget build(BuildContext context) =>
      ListView(padding: const EdgeInsets.only(top: 8), children: [
        const NotifyCard(),
        NoxStack(slabs: [
          for (final profile in profiles)
            (
              noxToneOf(profile.uid),
              _MatchCard(
                profile: profile,
                match: matchesByOtherUid[profile.uid]!,
                currentUid: currentUid,
              )
            )
        ])
      ]);
}

class _MatchCard extends ConsumerWidget {
  const _MatchCard({
    required this.profile,
    required this.match,
    required this.currentUid,
  });
  final PublicProfile profile;
  final NoxMatch match;
  final String currentUid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final access = ref.watch(matchIdentityProvider(
        matchIdentityKey(match.userAUid, match.userBUid, currentUid)));
    final identity =
        !access.isLoading && !access.hasError ? access.valueOrNull : null;
    final name = profile.nameOr(l.isTurkish);
    final details = [
      if (profile.age != null) '${profile.age}',
      if (profile.city?.isNotEmpty == true) profile.city!,
    ];
    final sentence = profile.sentence?.trim() ?? '';
    final about = details.isNotEmpty ? details.join(' · ') : sentence;
    final person = Semantics(
        container: true,
        button: true,
        excludeSemantics: true,
        label:
            '${l.matchesCardSemantics(name, profile.age, profile.city)}${profile.verified ? ' ${l.verifiedLabel}.' : ''}',
        child: InkWell(
            borderRadius: BorderRadius.circular(28),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) =>
                    PublicProfileDetailPage(profile: profile, matched: true))),
            child: Row(children: [
              _ProfilePhoto(
                  uid: profile.uid, avatar: profile.avatar, identity: identity),
              const SizedBox(width: 12),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    NoxName(name,
                        verified: profile.verified,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: NoxType.style(800,
                            size: 18,
                            height: 1.25,
                            color: noxToneOf(profile.uid).ink)),
                    if (about.isNotEmpty)
                      Text(about,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 14, height: 1.3)),
                  ])),
            ])));
    final action = _DiscoveryAction(match: match, currentUid: currentUid);
    // Very large text needs the whole width for the name.
    return MediaQuery.textScalerOf(context).scale(10) > 14
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [person, const SizedBox(height: 10), action])
        : Row(children: [
            Expanded(child: person),
            const SizedBox(width: 10),
            action
          ]);
  }
}

class _DiscoveryAction extends ConsumerStatefulWidget {
  const _DiscoveryAction({required this.match, required this.currentUid});
  final NoxMatch match;
  final String currentUid;
  @override
  ConsumerState<_DiscoveryAction> createState() => _DiscoveryActionState();
}

class _DiscoveryActionState extends ConsumerState<_DiscoveryAction> {
  bool _busy = false;

  /// One path per match: questions, hidden chat, then the open chat.
  String _label(DiscoverySessionStatus? status) => switch (status) {
        DiscoverySessionStatus.questions => 'Sorular',
        DiscoverySessionStatus.hiddenChat => 'Sohbet',
        DiscoverySessionStatus.revealed => 'Sohbet',
        DiscoverySessionStatus.closed => 'Gör',
        null => 'Başla',
      };

  @override
  Widget build(BuildContext context) {
    final key = matchIdentityKey(
        widget.match.userAUid, widget.match.userBUid, widget.currentUid);
    final session = ref.watch(revealSessionProvider(key));
    final unread = ref.watch(inboxEntryProvider(key.sessionId))?.unread ?? 0;
    final button = FilledButton(
        style: FilledButton.styleFrom(
            minimumSize: const Size(64, 48),
            padding: const EdgeInsets.symmetric(horizontal: 18)),
        onPressed: _busy
            ? null
            : () async {
                if (_busy) return;
                final uid = ref.read(authControllerProvider).user?.id;
                if (uid != widget.currentUid ||
                    (uid != widget.match.userAUid &&
                        uid != widget.match.userBUid)) return;
                setState(() => _busy = true);
                try {
                  final session = await ref
                      .read(discoverySessionRepositoryProvider)
                      .createSessionIfNeeded(
                          widget.match.userAUid, widget.match.userBUid);
                  if (!context.mounted ||
                      ref.read(authControllerProvider).user?.id != uid) return;
                  ref.invalidate(discoveryRoomProvider(uid!));
                  // Reading a session that did not exist yet ended the stream.
                  ref.invalidate(revealSessionProvider(key));
                  context.push(discoverySessionLocation(session));
                } catch (_) {
                  if (context.mounted)
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                        content: Text(
                            'Keşif oturumu açılamadı. Tekrar deneyebilirsin.')));
                } finally {
                  if (mounted) setState(() => _busy = false);
                }
              },
        child: Text(
            _busy
                ? '…'
                : _label(session.hasError ? null : session.valueOrNull?.status),
            textAlign: TextAlign.center));
    if (unread == 0) return button;
    return Semantics(
        hint: AppLocalizations.of(context).unreadNews(unread),
        child: Stack(clipBehavior: Clip.none, children: [
          button,
          Positioned(
              top: -4,
              right: -4,
              child: ExcludeSemantics(child: UnreadMark(unread))),
        ]));
  }
}

class _ProfilePhoto extends StatelessWidget {
  const _ProfilePhoto(
      {required this.uid, required this.avatar, required this.identity});
  final String? avatar;
  final String uid;
  final RevealedProfile? identity;

  @override
  Widget build(BuildContext context) {
    final emblem = NoxEmblem(uid: uid, avatar: avatar, size: 56, inverse: true);
    if (identity == null || identity!.photos.isEmpty) return emblem;
    return ClipOval(
        child: Image.memory(identity!.photos.first,
            width: 56,
            height: 56,
            cacheWidth: 168,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => emblem));
  }
}

class _CardSkeleton extends StatelessWidget {
  const _CardSkeleton();

  @override
  Widget build(BuildContext context) => ListView(
        key: const ValueKey('match-card-skeleton'),
        padding: const EdgeInsets.all(20),
        children: List.generate(
            3,
            (_) => Container(
                  height: 92,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: NoxPalette.card.withValues(alpha: .7),
                    borderRadius: BorderRadius.circular(NoxRadius.card),
                  ),
                )),
      );
}

class _Message extends StatelessWidget {
  const _Message({
    required this.title,
    this.body,
    required this.actionLabel,
    required this.onPressed,
  });
  final String title;
  final String? body;
  final String actionLabel;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Center(
      child: SingleChildScrollView(
          child: NoxStatus(
              icon: Icons.favorite_border_rounded,
              title: title,
              body: body,
              actionLabel: actionLabel,
              onAction: onPressed,
              primary: true)));
}
