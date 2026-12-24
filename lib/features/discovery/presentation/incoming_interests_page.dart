import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/theme/nox_theme.dart';
import '../../../core/widgets/nox_emblem.dart';
import '../../../core/widgets/nox_ui.dart';
import '../../auth/application/auth_controller.dart';
import '../../interest/application/incoming_interests_controller.dart';
import '../../interest/application/interest_controller.dart';
import '../../interest/domain/interaction.dart';
import '../application/discovery_controller.dart';
import '../domain/anonymous_alias.dart';
import 'public_profile_detail_page.dart';
import '../../onboarding/presentation/widgets/opening_theme.dart';

class IncomingInterestsPage extends ConsumerWidget {
  const IncomingInterestsPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final state = ref.watch(incomingInterestsControllerProvider);
    if (!ref.watch(premiumStateProvider)) {
      final style = Theme.of(context).textTheme.titleLarge!;
      final width = (MediaQuery.sizeOf(context).width -
              32 -
              (Navigator.of(context).canPop() ? 56 : 0))
          .clamp(1.0, double.infinity)
          .toDouble();
      final titleSize = TextPainter(
          text: TextSpan(text: l.incomingInterestsTitle, style: style),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context))
        ..layout(maxWidth: width);
      return OpeningTheme(
          child: Scaffold(
        appBar: AppBar(
            toolbarHeight:
                (titleSize.height + 24).clamp(56.0, double.infinity).toDouble(),
            title: Text(l.incomingInterestsTitle,
                style: style,
                maxLines: titleSize.computeLineMetrics().length,
                softWrap: true,
                overflow: TextOverflow.visible)),
        body: const NoxBackdrop(child: _FreeGate()),
      ));
    }
    return OpeningTheme(
        child: Scaffold(
            appBar: AppBar(title: Text(l.incomingInterestsTitle)),
            body: NoxBackdrop(
                child: state.when(
                    loading: () => const _Skeleton(),
                    error: (_, __) => _Centered(
                        child: NoxStatus(
                            icon: Icons.cloud_off_rounded,
                            title: l.discoveryIncomingUnavailable,
                            actionLabel: l.discoveryIncomingRetry,
                            onAction: () => ref
                                .read(incomingInterestsControllerProvider
                                    .notifier)
                                .retry())),
                    data: (data) => data.items.isEmpty
                        ? _Centered(
                            child: NoxStatus(
                                icon: Icons.favorite_border_rounded,
                                title: l.discoveryIncomingEmptyTitle,
                                body: l.discoveryIncomingEmptyBody,
                                actionLabel: l.discoveryIncomingContinue,
                                onAction: () => Navigator.pop(context)))
                        : ListView(
                            padding: const EdgeInsets.all(20),
                            children: [
                                for (final item in data.items)
                                  _InterestCard(item: item),
                                if (data.hasMore)
                                  TextButton(
                                      onPressed: data.loadingMore
                                          ? null
                                          : () => ref
                                              .read(
                                                  incomingInterestsControllerProvider
                                                      .notifier)
                                              .loadMore(),
                                      child: data.loadingMore
                                          ? const CircularProgressIndicator()
                                          : Text(l.discoveryLoadMore))
                              ])))));
  }
}

class _Centered extends StatelessWidget {
  const _Centered({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) =>
      Center(child: SingleChildScrollView(child: child));
}

class _FreeGate extends ConsumerWidget {
  const _FreeGate();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final summary = ref.watch(incomingInterestSummaryProvider(
        ref.watch(authControllerProvider).user?.id ?? ''));
    return LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
            child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: Center(
                    child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 440),
                        child: summary.when(
                            loading: () => const Center(
                                child: CircularProgressIndicator()),
                            error: (_, __) =>
                                Text(l.discoveryIncomingUnavailable),
                            data: (s) => Padding(
                                padding: const EdgeInsets.all(24),
                                child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      const Align(
                                          alignment: Alignment.centerLeft,
                                          child: NoxIconDisc(
                                              Icons.favorite_border_rounded,
                                              size: 88,
                                              tone: NoxTone.pink)),
                                      const SizedBox(height: 24),
                                      Text(l.discoveryIncomingLikes(s.likes),
                                          style: Theme.of(context)
                                              .textTheme
                                              .headlineMedium),
                                      if (s.specialInterests > 0) ...[
                                        const SizedBox(height: 8),
                                        Text(
                                            l.discoveryIncomingSpecialInterests(
                                                s.specialInterests)),
                                      ],
                                      const SizedBox(height: 12),
                                      Text(l.incomingPremiumBody,
                                          style: const TextStyle(
                                              color: NoxPalette.muted,
                                              height: 1.45)),
                                      const SizedBox(height: 28),
                                      FilledButton(
                                          onPressed: () =>
                                              context.push('/premium'),
                                          child:
                                              Text(l.discoveryExplorePremium))
                                    ]))))))));
  }
}

class _InterestCard extends ConsumerWidget {
  const _InterestCard({required this.item});
  final IncomingInterest item;
  Future<void> _likeBack(BuildContext context, WidgetRef ref) async {
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final uid = ref.read(authControllerProvider).user?.id;
    if (uid == null) return;
    final result = await ref
        .read(interestControllerProvider.notifier)
        .sendWithMatch(Interaction(
            fromUid: uid, toUid: item.profile.uid, type: InteractionType.like));
    if (result.sent) {
      ref
          .read(incomingInterestsControllerProvider.notifier)
          .remove(item.profile.uid);
      ref
          .read(discoveryControllerProvider.notifier)
          .removeProfile(item.profile.uid);
    }
    messenger.showSnackBar(SnackBar(
        content: Text(!result.sent
            ? l.discoveryError
            : result.createdMatch == null
                ? l.incomingLikeLabel
                : l.matchFeedbackTitle)));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final p = item.profile;
    final alias = anonymousAlias(p.uid, turkish: l.isTurkish);
    final special = item.interaction.type.name == 'specialInterest';
    return Semantics(
        label:
            '$alias${p.age == null ? '' : ', ${p.age}'}${p.city == null ? '' : ', ${p.city}'}. ${special ? l.discoverySpecialInterest : l.incomingLikeLabel}',
        child: Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: NoxSlab(
                tone: noxToneOf(p.uid),
                radius: BorderRadius.circular(30),
                padding: const EdgeInsets.fromLTRB(20, 18, 14, 18),
                onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => PublicProfileDetailPage(profile: p))),
                child: Builder(
                    builder: (context) => Row(children: [
                          Expanded(
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                Text(alias,
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineSmall),
                                const SizedBox(height: 4),
                                Text(special
                                    ? '${l.discoverySpecialInterest}${item.interaction.reason == null ? '' : ' · ${l.discoverySpecialInterestReason(item.interaction.reason!)}'}'
                                    : l.incomingLikeLabel),
                              ])),
                          const SizedBox(width: 10),
                          IconButton.filled(
                              tooltip: l.discoveryLike,
                              onPressed: () => _likeBack(context, ref),
                              style: IconButton.styleFrom(
                                  fixedSize: const Size(56, 56),
                                  backgroundColor: noxToneOf(p.uid).ink,
                                  foregroundColor: noxToneOf(p.uid).slab),
                              icon:
                                  const Icon(Icons.favorite_rounded, size: 24)),
                        ])))));
  }
}

class _Skeleton extends StatelessWidget {
  const _Skeleton();
  @override
  Widget build(BuildContext context) => ListView(children: [
        for (var i = 0; i < 3; i++)
          Container(
              height: 110,
              margin: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                  color: NoxPalette.raised,
                  borderRadius: BorderRadius.circular(20)))
      ]);
}
