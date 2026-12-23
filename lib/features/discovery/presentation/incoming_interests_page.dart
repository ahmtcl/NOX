import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/theme/nox_theme.dart';
import '../../auth/application/auth_controller.dart';
import '../../interest/application/incoming_interests_controller.dart';
import '../../interest/application/interest_controller.dart';
import '../../interest/domain/interaction.dart';
import '../application/discovery_controller.dart';
import '../domain/anonymous_alias.dart';
import 'public_profile_detail_page.dart';
import '../../onboarding/presentation/widgets/opening_theme.dart';
import '../../splash/presentation/welcome_page.dart';

class IncomingInterestsPage extends ConsumerWidget {
  const IncomingInterestsPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final state = ref.watch(incomingInterestsControllerProvider);
    if (!ref.watch(premiumStateProvider)) {
      final style = Theme.of(context).textTheme.titleLarge!.copyWith(
          fontFamily: NoxTypography.editorial, color: WelcomePage.navy);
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
            backgroundColor: WelcomePage.cream,
            foregroundColor: WelcomePage.navy,
            toolbarHeight:
                (titleSize.height + 24).clamp(56.0, double.infinity).toDouble(),
            title: Text(l.incomingInterestsTitle,
                style: style,
                maxLines: titleSize.computeLineMetrics().length,
                softWrap: true,
                overflow: TextOverflow.visible)),
        body: const Stack(children: [
          Positioned.fill(child: WelcomeBackground()),
          SafeArea(child: _FreeGate()),
        ]),
      ));
    }
    return Scaffold(
        appBar: AppBar(title: Text(l.incomingInterestsTitle)),
        body: ref.watch(premiumStateProvider)
            ? state.when(
                loading: () => const _Skeleton(),
                error: (_, __) => Center(
                    child: TextButton(
                        onPressed: () => ref
                            .read(incomingInterestsControllerProvider.notifier)
                            .retry(),
                        child: Text(l.discoveryIncomingRetry))),
                data: (data) => data.items.isEmpty
                    ? Center(
                        child:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                        Text(l.discoveryIncomingEmptyTitle),
                        const SizedBox(height: 8),
                        Text(l.discoveryIncomingEmptyBody),
                        TextButton(
                            onPressed: () => Navigator.pop(context),
                            child: Text(l.discoveryIncomingContinue))
                      ]))
                    : ListView(children: [
                        for (final item in data.items)
                          _InterestCard(item: item),
                        if (data.hasMore)
                          TextButton(
                              onPressed: data.loadingMore
                                  ? null
                                  : () => ref
                                      .read(incomingInterestsControllerProvider
                                          .notifier)
                                      .loadMore(),
                              child: data.loadingMore
                                  ? const CircularProgressIndicator()
                                  : Text(l.discoveryLoadMore))
                      ]))
            : _FreeGate());
  }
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
                                    children: [
                                      Text(l.discoveryIncomingLikes(s.likes)),
                                      if (s.specialInterests > 0)
                                        Text(
                                            l.discoveryIncomingSpecialInterests(
                                                s.specialInterests)),
                                      const SizedBox(height: 16),
                                      Text(l.incomingPremiumBody,
                                          textAlign: TextAlign.center),
                                      const SizedBox(height: 24),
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
        child: Card(
            child: ListTile(
                onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => PublicProfileDetailPage(profile: p))),
                leading: const Icon(Icons.person_outline),
                title: Text(alias),
                subtitle: Text(special
                    ? '${l.discoverySpecialInterest}${item.interaction.reason == null ? '' : ' · ${l.discoverySpecialInterestReason(item.interaction.reason!)}'}'
                    : l.incomingLikeLabel),
                trailing: IconButton(
                    tooltip: l.discoveryLike,
                    onPressed: () => _likeBack(context, ref),
                    icon: const Icon(Icons.favorite_border_rounded)))));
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
                  color: NoxColors.elevatedSurface,
                  borderRadius: BorderRadius.circular(20)))
      ]);
}
