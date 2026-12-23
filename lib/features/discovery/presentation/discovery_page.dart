import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/theme/nox_theme.dart';
import '../../splash/presentation/welcome_page.dart';
import '../../onboarding/presentation/widgets/opening_theme.dart';
import '../../auth/application/auth_controller.dart';
import '../../interest/application/interest_controller.dart';
import '../../interest/domain/interaction.dart';
import '../../interest/domain/interest_repository.dart';
import '../../match/domain/match.dart';
import '../application/discovery_controller.dart';
import '../../profile/application/personal_profile_provider.dart';
import '../domain/anonymous_alias.dart';
import '../domain/common_ground.dart';
import '../domain/public_profile.dart';
import 'public_profile_detail_page.dart';

class DiscoveryPage extends StatelessWidget {
  const DiscoveryPage({super.key});
  @override
  Widget build(BuildContext context) =>
      const OpeningTheme(child: _DiscoveryContent());
}

class _DiscoveryContent extends ConsumerWidget {
  const _DiscoveryContent();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final state = ref.watch(discoveryControllerProvider);
    final uid = ref.watch(authControllerProvider).user?.id;
    final incoming = uid == null
        ? const AsyncData<IncomingInterestSummary>(IncomingInterestSummary())
        : ref.watch(incomingInterestSummaryProvider(uid));
    final isPremium = ref.watch(premiumStateProvider);
    final titleStyle = Theme.of(context)
        .textTheme
        .titleLarge!
        .copyWith(fontFamily: NoxTypography.editorial, color: WelcomePage.navy);
    final titleWidth = (MediaQuery.sizeOf(context).width -
            40 -
            56 -
            (Navigator.of(context).canPop() ? 56 : 0))
        .clamp(1.0, double.infinity)
        .toDouble();
    final interest = ref.watch(discoveryInterestProvider);
    final mine = ref.watch(personalProfileProvider).valueOrNull;
    final titleSize = TextPainter(
        text: TextSpan(text: l.discoveryTitle, style: titleStyle),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context))
      ..layout(maxWidth: titleWidth);
    return Scaffold(
        appBar: AppBar(
            titleSpacing: 20,
            toolbarHeight:
                (titleSize.height + 24).clamp(56.0, double.infinity).toDouble(),
            backgroundColor: WelcomePage.cream,
            foregroundColor: WelcomePage.navy,
            title: Text(l.discoveryTitle,
                style: titleStyle,
                maxLines: titleSize.computeLineMetrics().length,
                softWrap: true,
                overflow: TextOverflow.visible),
            actions: [
              IconButton(
                  onPressed: () => context.push('/discovery/room'),
                  tooltip: 'Keşif Odası',
                  icon: const Icon(Icons.forum_outlined))
            ],
            bottom: PreferredSize(
                preferredSize: const Size.fromHeight(56),
                child: TextButton(
                    onPressed: () => context.push('/discovery/categories'),
                    child: const Text('İlgi Alanları')))),
        body: DecoratedBox(
            decoration: const BoxDecoration(color: WelcomePage.cream),
            child: SafeArea(
                child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: state.when(
                      loading: () => ListView(children: [
                        _IncomingInterestCard(
                            incoming: incoming,
                            isPremium: isPremium,
                            onRetry: () => _retryIncoming(ref, uid),
                            onCta: () => _openIncoming(context)),
                        const SizedBox(height: 18),
                        const _Skeleton()
                      ]),
                      error: (_, __) => ListView(children: [
                        _IncomingInterestCard(
                            incoming: incoming,
                            isPremium: isPremium,
                            onRetry: () => _retryIncoming(ref, uid),
                            onCta: () => _openIncoming(context)),
                        const SizedBox(height: 24),
                        _Message(
                            l.discoveryError,
                            null,
                            l.profileRetry,
                            () => ref
                                .read(discoveryControllerProvider.notifier)
                                .retry())
                      ]),
                      data: (all) {
                        final items = interest == null
                            ? all
                            : all
                                .where((p) => hasInterest(p, interest))
                                .toList();
                        final hasMore = ref
                            .read(discoveryControllerProvider.notifier)
                            .hasMore;
                        return items.isEmpty
                            ? ListView(children: [
                                _IncomingInterestCard(
                                    incoming: incoming,
                                    isPremium: isPremium,
                                    onRetry: () => _retryIncoming(ref, uid),
                                    onCta: () => _openIncoming(context)),
                                if (interest != null) _InterestChip(interest),
                                const SizedBox(height: 24),
                                // An empty filter may still have people ahead.
                                if (hasMore)
                                  _Message(
                                      l.discoveryEmpty,
                                      null,
                                      l.discoveryLoadMore,
                                      () => ref
                                          .read(discoveryControllerProvider
                                              .notifier)
                                          .loadMore())
                                else
                                  _Message(
                                      l.discoveryEmpty,
                                      l.discoveryEmptyBody,
                                      l.profileRetry,
                                      () => ref
                                          .read(discoveryControllerProvider
                                              .notifier)
                                          .retry())
                              ])
                            : ListView(children: [
                                _IncomingInterestCard(
                                    incoming: incoming,
                                    isPremium: isPremium,
                                    onRetry: () => _retryIncoming(ref, uid),
                                    onCta: () => _openIncoming(context)),
                                if (interest != null) _InterestChip(interest),
                                const SizedBox(height: 18),
                                for (final item in items)
                                  Padding(
                                      padding:
                                          const EdgeInsets.only(bottom: 16),
                                      child: _Card(
                                        item,
                                        common: commonGround(mine, item),
                                        onPass: () => _sendInteraction(context,
                                            ref, item, InteractionType.pass),
                                        onLike: () => _sendInteraction(context,
                                            ref, item, InteractionType.like),
                                        onSpecialInterest: () =>
                                            _handleSpecialInterest(
                                                context, ref, item),
                                      )),
                                if (hasMore)
                                  TextButton(
                                      onPressed: () => ref
                                          .read(discoveryControllerProvider
                                              .notifier)
                                          .loadMore(),
                                      child: Text(l.discoveryLoadMore)),
                              ]);
                      },
                    )))));
  }

  void _retryIncoming(WidgetRef ref, String? uid) {
    if (uid != null) ref.invalidate(incomingInterestSummaryProvider(uid));
  }

  void _openIncoming(BuildContext context) =>
      context.push('/discovery/interests');

  Future<void> _sendInteraction(BuildContext context, WidgetRef ref,
      PublicProfile profile, InteractionType type) async {
    final fromUid = ref.read(authControllerProvider).user?.id;
    if (fromUid == null) return;
    final result = await ref
        .read(interestControllerProvider.notifier)
        .sendWithMatch(
            Interaction(fromUid: fromUid, toUid: profile.uid, type: type));
    if (result.sent) {
      ref.read(discoveryControllerProvider.notifier).removeProfile(profile.uid);
      if (result.createdMatch != null && context.mounted) {
        _showMatchFeedback(context);
      }
    } else if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context).discoveryError)),
      );
    }
  }

  Future<void> _handleSpecialInterest(
      BuildContext context, WidgetRef ref, PublicProfile profile) async {
    if (ref.read(premiumStateProvider)) {
      NoxMatch? createdMatch;
      final sent = await showModalBottomSheet<bool>(
          context: context,
          isScrollControlled: true,
          backgroundColor: WelcomePage.cream,
          shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
          builder: (_) => _SpecialInterestReasonSheet(onSubmit: (reason) async {
                final result =
                    await _submitSpecialInterest(ref, profile, reason);
                createdMatch = result.createdMatch;
                return result.sent;
              }));
      if (sent == true && context.mounted) {
        if (createdMatch != null) {
          _showMatchFeedback(context);
        } else {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text(
                  AppLocalizations.of(context).discoverySpecialInterestSent)));
        }
      }
      return;
    }
    final l = AppLocalizations.of(context);
    showModalBottomSheet<void>(
        context: context,
        backgroundColor: WelcomePage.cream,
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
        builder: (sheetContext) => Padding(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(l.discoverySpecialInterest,
                  style: Theme.of(sheetContext).textTheme.titleLarge),
              const SizedBox(height: 12),
              Text(l.discoverySpecialInterestBody,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: WelcomePage.navy)),
              const SizedBox(height: 8),
              Text(l.discoverySpecialInterestPremiumNote,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: WelcomePage.navy)),
              const SizedBox(height: 24),
              SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                      onPressed: () {
                        Navigator.of(sheetContext).pop();
                        context.push('/premium');
                      },
                      child: Text(l.discoveryExplorePremium))),
              TextButton(
                  onPressed: () => Navigator.of(sheetContext).pop(),
                  child: Text(l.discoveryNotNow))
            ])));
  }

  Future<InteractionSendResult> _submitSpecialInterest(WidgetRef ref,
      PublicProfile profile, SpecialInterestReason reason) async {
    final fromUid = ref.read(authControllerProvider).user?.id;
    if (fromUid == null) return const InteractionSendResult();
    final result = await ref
        .read(interestControllerProvider.notifier)
        .sendWithMatch(Interaction(
            fromUid: fromUid,
            toUid: profile.uid,
            type: InteractionType.specialInterest,
            reason: reason));
    if (result.sent) {
      ref.read(discoveryControllerProvider.notifier).removeProfile(profile.uid);
    }
    return result;
  }

  void _showMatchFeedback(BuildContext context) => showDialog<void>(
      context: context,
      builder: (dialogContext) {
        final l = AppLocalizations.of(dialogContext);
        return AlertDialog(
          icon: const Icon(Icons.favorite_rounded, color: NoxColors.danger),
          title: Text(l.matchFeedbackTitle, textAlign: TextAlign.center),
          content: Text(l.matchFeedbackBody, textAlign: TextAlign.center),
          actionsAlignment: MainAxisAlignment.center,
          actions: [
            FilledButton(
                onPressed: () {
                  Navigator.of(dialogContext).pop();
                  context.go('/matches');
                },
                child: Text(l.matchFeedbackViewMatches)),
            TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(l.matchFeedbackContinue)),
          ],
        );
      });
}

class _IncomingInterestCard extends StatelessWidget {
  const _IncomingInterestCard(
      {required this.incoming,
      required this.isPremium,
      required this.onRetry,
      required this.onCta});
  final AsyncValue<IncomingInterestSummary> incoming;
  final bool isPremium;
  final VoidCallback onRetry, onCta;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return incoming.when(
        loading: () => const _IncomingInterestSkeleton(),
        error: (_, __) => Semantics(
            label:
                '${l.discoveryIncomingTitle}. ${l.discoveryIncomingUnavailable}',
            child: _IncomingInterestSurface(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(l.discoveryIncomingTitle,
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  Text(l.discoveryIncomingUnavailable,
                      style: const TextStyle(color: WelcomePage.navy)),
                  const SizedBox(height: 8),
                  TextButton(
                      onPressed: onRetry, child: Text(l.discoveryIncomingRetry))
                ]))),
        data: (summary) => Semantics(
            label: l.discoveryIncomingSemantic(
                summary.likes, summary.specialInterests, summary.isEmpty),
            child: _IncomingInterestSurface(
                child: summary.isEmpty
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                            Text(l.discoveryIncomingTitle,
                                style: Theme.of(context).textTheme.titleMedium),
                            const SizedBox(height: 12),
                            Text(l.discoveryIncomingEmptyTitle),
                            const SizedBox(height: 4),
                            Text(l.discoveryIncomingEmptyBody,
                                style:
                                    const TextStyle(color: WelcomePage.navy)),
                            const SizedBox(height: 12),
                            _IncomingCta(
                                label: l.discoveryIncomingContinue,
                                onPressed: onCta)
                          ])
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                            Text(l.discoveryIncomingTitle,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(
                                        fontFamily: NoxTypography.editorial,
                                        fontWeight: FontWeight.w400)),
                            const SizedBox(height: 12),
                            Text(l.discoveryIncomingLikes(summary.likes)),
                            if (summary.specialInterests > 0) ...[
                              const SizedBox(height: 6),
                              Text(
                                  l.discoveryIncomingSpecialInterests(
                                      summary.specialInterests),
                                  style:
                                      const TextStyle(color: WelcomePage.navy))
                            ],
                            const SizedBox(height: 12),
                            Align(
                                alignment: Alignment.centerRight,
                                child: _IncomingCta(
                                    label: isPremium
                                        ? l.discoveryIncomingViewPremium
                                        : l.discoveryIncomingView,
                                    onPressed: onCta))
                          ]))));
  }
}

class _IncomingInterestSurface extends StatelessWidget {
  const _IncomingInterestSurface({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
      decoration: BoxDecoration(
          color: WelcomePage.cream,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: WelcomePage.navy.withValues(alpha: .32)),
          boxShadow: [
            BoxShadow(
                color: WelcomePage.navy.withValues(alpha: .12), blurRadius: 18)
          ]),
      child: Padding(padding: const EdgeInsets.all(18), child: child));
}

class _IncomingInterestSkeleton extends StatelessWidget {
  const _IncomingInterestSkeleton();

  @override
  Widget build(BuildContext context) => Semantics(
      label: AppLocalizations.of(context).discoveryIncomingTitle,
      child: _IncomingInterestSurface(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
            height: 18,
            width: 140,
            decoration: BoxDecoration(
                color: const Color(0xFFEDE9F1),
                borderRadius: BorderRadius.circular(8))),
        const SizedBox(height: 14),
        Container(
            height: 14,
            width: 210,
            decoration: BoxDecoration(
                color: const Color(0xFFEDE9F1),
                borderRadius: BorderRadius.circular(8))),
        const SizedBox(height: 8),
        Container(
            height: 14,
            width: 170,
            decoration: BoxDecoration(
                color: const Color(0xFFEDE9F1),
                borderRadius: BorderRadius.circular(8)))
      ])));
}

class _IncomingCta extends StatelessWidget {
  const _IncomingCta({required this.label, required this.onPressed});
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => SizedBox(
      height: 48, child: TextButton(onPressed: onPressed, child: Text(label)));
}

class _InterestChip extends ConsumerWidget {
  const _InterestChip(this.interest);
  final String interest;
  @override
  Widget build(BuildContext context, WidgetRef ref) => Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Align(
          alignment: Alignment.centerLeft,
          child: InputChip(
              label: Text(interest),
              deleteButtonTooltipMessage: 'Filtreyi kaldır',
              onDeleted: () =>
                  ref.read(discoveryInterestProvider.notifier).state = null)));
}

class _Card extends StatelessWidget {
  const _Card(this.profile,
      {required this.common,
      required this.onPass,
      required this.onLike,
      required this.onSpecialInterest});
  final PublicProfile profile;
  final List<String> common;
  final VoidCallback onPass, onLike, onSpecialInterest;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final alias = anonymousAlias(profile.uid, turkish: l.isTurkish);
    return Semantics(
        button: true,
        label: l.discoverySemantic(alias, profile.age, profile.city,
            (profile.personalityTraits ?? []).map(l.profileOption).toList()),
        child: InkWell(
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => PublicProfileDetailPage(profile: profile))),
            borderRadius: BorderRadius.circular(26),
            child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                    color: WelcomePage.cream,
                    borderRadius: BorderRadius.circular(26),
                    border: Border.all(color: const Color(0xFFE5DAD3))),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 12),
                      Text(
                          '$alias${profile.age == null ? '' : ', ${profile.age}'}',
                          style: Theme.of(context).textTheme.titleLarge),
                      if (profile.city != null)
                        Text(profile.city!,
                            style: const TextStyle(color: WelcomePage.navy)),
                      const SizedBox(height: 12),
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        for (final tag
                            in (profile.personalityTraits ?? []).take(4))
                          Chip(label: Text(l.profileOption(tag)))
                      ]),
                      if (common.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Text('✦ ${l.discoveryCommonGround(common.length)}',
                            style: Theme.of(context).textTheme.titleSmall),
                        Text(common.take(5).map(l.profileOption).join(' · '),
                            style: const TextStyle(color: WelcomePage.navy)),
                      ],
                      const SizedBox(height: 16),
                      Wrap(
                          alignment: WrapAlignment.spaceEvenly,
                          spacing: 8,
                          runSpacing: 16,
                          children: [
                            _ActionButton(
                                icon: Icons.close_rounded,
                                label: l.discoveryPass,
                                color: NoxColors.danger,
                                onPressed: onPass),
                            _ActionButton(
                                icon: Icons.favorite_border_rounded,
                                label: l.discoveryLike,
                                color: WelcomePage.navy,
                                onPressed: onLike),
                            _ActionButton(
                                icon: Icons.auto_awesome_rounded,
                                label: l.discoverySpecialInterest,
                                color: WelcomePage.navy,
                                onPressed: onSpecialInterest)
                          ])
                    ]))));
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton(
      {required this.icon,
      required this.label,
      required this.color,
      required this.onPressed});
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 76,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          IconButton.filledTonal(
            onPressed: onPressed,
            tooltip: label,
            style: IconButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: color,
                minimumSize: const Size(56, 56),
                shape: const CircleBorder()),
            icon: Icon(icon, size: 28),
          ),
          const SizedBox(height: 8),
          GestureDetector(
              onTap: onPressed,
              child: Text(label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: WelcomePage.navy))),
        ]),
      );
}

class _SpecialInterestReasonSheet extends StatefulWidget {
  const _SpecialInterestReasonSheet({required this.onSubmit});
  final Future<bool> Function(SpecialInterestReason reason) onSubmit;

  @override
  State<_SpecialInterestReasonSheet> createState() =>
      _SpecialInterestReasonSheetState();
}

class _SpecialInterestReasonSheetState
    extends State<_SpecialInterestReasonSheet> {
  static const _reasons = [
    (SpecialInterestReason.personality, '🧠'),
    (SpecialInterestReason.humor, '😂'),
    (SpecialInterestReason.music, '🎵'),
    (SpecialInterestReason.lifestyle, '🌎'),
    (SpecialInterestReason.profileEnergy, '📸'),
    (SpecialInterestReason.overall, '❤️'),
  ];
  SpecialInterestReason? _selected;
  var _submitting = false;

  Future<void> _submit() async {
    final reason = _selected;
    if (reason == null || _submitting) return;
    setState(() => _submitting = true);
    final sent = await widget.onSubmit(reason);
    if (!mounted) return;
    if (sent) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() => _submitting = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content:
            Text(AppLocalizations.of(context).discoverySpecialInterestFailed)));
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return SafeArea(
        child: Padding(
            padding: EdgeInsets.fromLTRB(
                24, 24, 24, 16 + MediaQuery.viewInsetsOf(context).bottom),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(l.discoverySpecialInterestReasonTitle,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              Text(l.discoverySpecialInterestReasonBody,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: WelcomePage.navy)),
              const SizedBox(height: 20),
              Wrap(spacing: 10, runSpacing: 10, children: [
                for (final option in _reasons)
                  _ReasonOption(
                      reason: option.$1,
                      emoji: option.$2,
                      selected: _selected == option.$1,
                      onTap: _submitting
                          ? null
                          : () => setState(() => _selected = option.$1))
              ]),
              const SizedBox(height: 24),
              SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: FilledButton(
                      onPressed:
                          _selected == null || _submitting ? null : _submit,
                      child: _submitting
                          ? Row(mainAxisSize: MainAxisSize.min, children: [
                              const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2)),
                              const SizedBox(width: 12),
                              Text(l.discoverySpecialInterestLoading)
                            ])
                          : Text(l.discoverySpecialInterestSend)))
            ])));
  }
}

class _ReasonOption extends StatelessWidget {
  const _ReasonOption(
      {required this.reason,
      required this.emoji,
      required this.selected,
      required this.onTap});
  final SpecialInterestReason reason;
  final String emoji;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final color = selected ? WelcomePage.navy : WelcomePage.navy;
    return Semantics(
        button: true,
        selected: selected,
        excludeSemantics: true,
        label: l.discoveryReasonSelectionSemantics(reason, selected),
        child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(16),
            child: AnimatedContainer(
                duration: Duration.zero,
                constraints: const BoxConstraints(minHeight: 48),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                    color: selected
                        ? WelcomePage.navy.withValues(alpha: .24)
                        : const Color(0xFFEDE9F1),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                        color: selected
                            ? WelcomePage.navy
                            : color.withValues(alpha: .3)),
                    boxShadow: selected
                        ? [
                            BoxShadow(
                                color: WelcomePage.navy.withValues(alpha: .22),
                                blurRadius: 14)
                          ]
                        : null),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(emoji),
                  const SizedBox(width: 8),
                  Text(l.discoverySpecialInterestReason(reason),
                      style: TextStyle(color: color))
                ]))));
  }
}

class _Skeleton extends StatelessWidget {
  const _Skeleton();
  @override
  Widget build(BuildContext context) => Column(children: [
        for (var i = 0; i < 2; i++)
          Container(
              height: 330,
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                  color: WelcomePage.cream,
                  borderRadius: BorderRadius.circular(26)))
      ]);
}

class _Message extends StatelessWidget {
  const _Message(this.title, this.body, this.action, this.onAction);
  final String title, action;
  final String? body;
  final VoidCallback onAction;
  @override
  Widget build(BuildContext context) => Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.auto_awesome_outlined,
            size: 44, color: WelcomePage.navy),
        const SizedBox(height: 16),
        Text(title, textAlign: TextAlign.center),
        if (body != null)
          Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(body!, textAlign: TextAlign.center)),
        const SizedBox(height: 16),
        FilledButton(onPressed: onAction, child: Text(action))
      ]));
}
