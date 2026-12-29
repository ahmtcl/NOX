import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/widgets/nox_verified.dart';
import '../../../core/theme/nox_theme.dart';
import '../../../core/widgets/nox_emblem.dart';
import '../../../core/widgets/nox_ui.dart';
import '../../onboarding/presentation/widgets/opening_theme.dart';
import '../../auth/application/auth_controller.dart';
import '../../interest/application/interest_controller.dart';
import '../../interest/domain/interaction.dart';
import '../../interest/domain/interest_repository.dart';
import '../../premium/application/membership_controller.dart';
import '../../premium/presentation/boost_mark.dart';
import '../../premium/presentation/swipe_limit_page.dart';
import '../../match/domain/match.dart';
import '../../visibility/application/presence_controller.dart';
import '../../visibility/presentation/deck_closed_view.dart';
import '../application/discovery_controller.dart';
import '../application/discovery_filter_controller.dart';
import '../application/discovery_photo_controller.dart';
import '../application/trip_controller.dart';
import '../../profile/application/personal_profile_provider.dart';
import '../../profile/domain/user_profile.dart';
import '../domain/cities.dart';
import '../domain/common_ground.dart';
import '../domain/member_guess.dart';
import '../domain/public_profile.dart';
import 'interest_answer.dart';
import 'member_poster.dart';
import 'public_profile_detail_page.dart';

class DiscoveryPage extends StatelessWidget {
  const DiscoveryPage({super.key});
  @override
  Widget build(BuildContext context) =>
      const OpeningTheme(child: _DiscoveryContent());
}

/// One person at a time: their character and their sentence.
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
    final isPremium = ref.watch(incomingAccessProvider);
    final filters = ref.watch(activeFilterCountProvider);
    final trip = ref.watch(tripProvider);
    final mine = ref.watch(personalProfileProvider).valueOrNull;
    final controller = ref.read(discoveryControllerProvider.notifier);

    Widget quiet(List<Widget> children) => Column(children: [
          SafeArea(
              bottom: false,
              child: _Header(
                  color: NoxPalette.text,
                  incoming: incoming,
                  onIncoming: () => _openIncoming(context),
                  onRetry: () => _retryIncoming(ref, uid))),
          Expanded(
              child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  children: children)),
        ]);
    final incomingCard = _IncomingInterestCard(
        incoming: incoming,
        isPremium: isPremium,
        onRetry: () => _retryIncoming(ref, uid),
        onCta: () => _openIncoming(context));

    if (ref.watch(deckClosedProvider) case final reason?) {
      return Scaffold(body: quiet([DeckClosedView(reason), incomingCard]));
    }
    return Scaffold(
        body: state.when(
      loading: () => quiet(const [SizedBox(height: 8), _Skeleton()]),
      error: (_, __) => quiet([
        _Message(l.discoveryError, null, l.profileRetry, controller.retry),
        incomingCard
      ]),
      data: (items) {
        if (items.isEmpty) {
          return quiet([
            // An empty page may still have people behind it.
            if (controller.hasMore)
              _Message(
                  trip != null
                      ? l.tripEmpty(turkishCities[trip.city]!)
                      : filters > 0
                          ? l.discoveryFilteredEmpty
                          : l.discoveryEmpty,
                  null,
                  l.discoveryLoadMore,
                  controller.loadMore)
            else if (trip != null)
              _Message(
                  l.tripEmpty(turkishCities[trip.city]!),
                  l.tripEmptyBody,
                  l.discoveryChangeFilters,
                  () => context.push('/discovery/filters'))
            else if (filters > 0)
              _Message(
                  l.discoveryFilteredEmpty,
                  l.discoveryFilteredEmptyBody,
                  l.discoveryChangeFilters,
                  () => context.push('/discovery/filters'))
            else
              _Message(l.discoveryEmpty, l.discoveryEmptyBody, l.profileRetry,
                  controller.retry),
            incomingCard
          ]);
        }
        final person = items.first;
        return _Deck(
          person: person,
          next: items.length > 1 ? items[1] : null,
          mine: mine,
          header: (color) => _Header(
              color: color,
              incoming: incoming,
              onIncoming: () => _openIncoming(context),
              onRetry: () => _retryIncoming(ref, uid)),
          onPass: () =>
              _sendInteraction(context, ref, person, InteractionType.pass),
          onLike: () =>
              _sendInteraction(context, ref, person, InteractionType.like),
          onSpecialInterest: () => _handleSpecialInterest(context, ref, person),
        );
      },
    ));
  }

  void _retryIncoming(WidgetRef ref, String? uid) {
    if (uid != null) ref.invalidate(incomingInterestSummaryProvider(uid));
  }

  /// Drops an answered person and quietly fetches more before the deck ends.
  void _advance(WidgetRef ref, String uid) {
    final controller = ref.read(discoveryControllerProvider.notifier)
      ..removeProfile(uid);
    final left = ref.read(discoveryControllerProvider).valueOrNull?.length ?? 0;
    if (left < 3 && controller.hasMore) {
      // A failed fetch leaves the "load more" button at the end of the deck.
      controller.loadMore().catchError((Object _) {});
    }
  }

  void _openIncoming(BuildContext context) =>
      context.push('/discovery/interests');

  /// Whether the answer reached the server.
  Future<bool> _sendInteraction(BuildContext context, WidgetRef ref,
      PublicProfile profile, InteractionType type) async {
    final fromUid = ref.read(authControllerProvider).user?.id;
    if (fromUid == null) return false;
    final membership = ref.read(membershipProvider.notifier);
    if (ref.read(membershipProvider).valueOrNull?.locked() ?? false) {
      SwipeLimitPage.open(context);
      return false;
    }
    final result = await ref
        .read(interestControllerProvider.notifier)
        .sendWithMatch(
            Interaction(fromUid: fromUid, toUid: profile.uid, type: type));
    if (result.sent) {
      membership.swiped();
      ref.read(lastPassedProvider.notifier).state =
          type == InteractionType.pass ? profile : null;
      _advance(ref, profile.uid);
      if (result.createdMatch != null && context.mounted) {
        _retryIncoming(ref, fromUid);
        showMatchCelebration(context, profile, result.createdMatch!);
      }
    } else if (ref.read(interestControllerProvider).error
        case InterestFailure(code: 'swipeLimit', :final wait?)) {
      membership.wait(wait);
      if (context.mounted) SwipeLimitPage.open(context);
    } else if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context).discoveryError)),
      );
    }
    return result.sent;
  }

  Future<void> _handleSpecialInterest(
      BuildContext context, WidgetRef ref, PublicProfile profile) async {
    if (ref.read(canSendSpecialProvider)) {
      final membership = ref.read(membershipProvider).valueOrNull;
      // The day may have turned since the last look, so ask before refusing.
      if (membership?.specials == 0 &&
          (await ref.read(membershipProvider.notifier).refresh())?.specials ==
              0) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text(AppLocalizations.of(context)
                  .discoverySpecialLimit(membership!.specialLimit))));
        }
        return;
      }
      if (!context.mounted) return;
      NoxMatch? createdMatch;
      final sent = await showModalBottomSheet<bool>(
          context: context,
          isScrollControlled: true,
          builder: (_) => _SpecialInterestReasonSheet(onSubmit: (reason) async {
                final result =
                    await _submitSpecialInterest(ref, profile, reason);
                createdMatch = result.createdMatch;
                return result.sent;
              }));
      if (sent == true && context.mounted) {
        if (createdMatch != null) {
          _retryIncoming(ref, ref.read(authControllerProvider).user?.id);
          showMatchCelebration(context, profile, createdMatch!);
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
        isScrollControlled: true,
        builder: (sheetContext) => SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(l.discoverySpecialInterest,
                  style: Theme.of(sheetContext).textTheme.titleLarge),
              const SizedBox(height: 12),
              Text(l.discoverySpecialInterestBody,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: NoxPalette.text)),
              const SizedBox(height: 8),
              Text(l.discoverySpecialInterestPremiumNote,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: NoxPalette.text)),
              const SizedBox(height: 24),
              SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                      onPressed: () {
                        Navigator.of(sheetContext).pop();
                        context.go('/premium');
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
      ref.read(membershipProvider.notifier).sentSpecial();
      ref.read(lastPassedProvider.notifier).state = null;
      _advance(ref, profile.uid);
    }
    return result;
  }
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
        error: (_, __) => _IncomingInterestSurface(
            semantics:
                '${l.discoveryIncomingTitle}. ${l.discoveryIncomingUnavailable}',
            lines: [l.discoveryIncomingUnavailable],
            action: l.discoveryIncomingRetry,
            onAction: onRetry),
        data: (summary) => _IncomingInterestSurface(
            semantics: l.discoveryIncomingSemantic(
                summary.likes, summary.specialInterests, summary.isEmpty),
            lines: summary.isEmpty
                ? [l.discoveryIncomingEmptyTitle, l.discoveryIncomingEmptyBody]
                : [
                    l.discoveryIncomingLikes(summary.likes),
                    if (summary.specialInterests > 0)
                      l.discoveryIncomingSpecialInterests(
                          summary.specialInterests)
                  ],
            action: summary.isEmpty
                ? l.discoveryIncomingContinue
                : isPremium
                    ? l.discoveryIncomingViewPremium
                    : l.discoveryIncomingView,
            onAction: onCta));
  }
}

class _IncomingInterestSurface extends StatelessWidget {
  const _IncomingInterestSurface(
      {required this.semantics,
      required this.lines,
      required this.action,
      required this.onAction});
  final String semantics, action;
  final List<String> lines;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Semantics(
        label: semantics,
        child: Padding(
            padding: const EdgeInsets.only(bottom: 20),
            child: NoxSlab(
                tone: NoxTone.pink,
                child: Builder(
                    builder: (context) => Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(l.discoveryIncomingTitle,
                                  style: Theme.of(context)
                                      .textTheme
                                      .headlineSmall),
                              for (final line in lines)
                                Padding(
                                    padding: const EdgeInsets.only(top: 6),
                                    child: Text(line)),
                              const SizedBox(height: 16),
                              FilledButton(
                                  onPressed: onAction, child: Text(action)),
                            ])))));
  }
}

class _IncomingInterestSkeleton extends StatelessWidget {
  const _IncomingInterestSkeleton();

  @override
  Widget build(BuildContext context) => Semantics(
      label: AppLocalizations.of(context).discoveryIncomingTitle,
      child: const NoxCard(child: SizedBox(height: 110)));
}

/// Name of the app, who is waiting for an answer, and the interest filter.
class _Header extends ConsumerWidget {
  const _Header(
      {required this.color,
      required this.incoming,
      required this.onIncoming,
      required this.onRetry});
  final Color color;
  final AsyncValue<IncomingInterestSummary> incoming;
  final VoidCallback onIncoming, onRetry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final summary = incoming.valueOrNull;
    final waiting =
        summary == null ? 0 : summary.likes + summary.specialInterests;
    final failed = incoming.hasError;
    final membership = ref.watch(membershipProvider).valueOrNull;
    final left = membership?.left();
    final passed = ref.watch(lastPassedProvider);
    final filters = ref.watch(activeFilterCountProvider);
    final trip = ref.watch(tripProvider);
    final style = NoxType.style(800, size: 16, color: color);
    return MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.3,
        child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 8, 6),
            child: Row(children: [
              Expanded(
                  child: Align(
                      alignment: Alignment.centerLeft,
                      heightFactor: 1,
                      child: BoostMark(
                          until: membership?.boostUntil, color: color))),
              if (membership != null && left != null)
                Tooltip(
                    message: l.discoverySwipesLeft(left),
                    excludeFromSemantics: true,
                    child: Semantics(
                        label: l.discoverySwipesLeft(left),
                        child: TextButton.icon(
                            style: TextButton.styleFrom(
                                foregroundColor: color,
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 10)),
                            onPressed: () => membership.locked()
                                ? SwipeLimitPage.open(context)
                                : context.go('/premium'),
                            icon: const Icon(Icons.swipe_rounded, size: 20),
                            label: ExcludeSemantics(
                                child: Text('$left', style: style))))),
              if (passed != null)
                IconButton(
                    tooltip: l.discoveryUndo,
                    color: color,
                    icon: const Icon(Icons.undo_rounded),
                    onPressed: () {
                      if (!ref.read(premiumStateProvider)) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                            content: Text(l.discoveryUndoPlans),
                            action: SnackBarAction(
                                label: l.discoveryPlans,
                                onPressed: () => context.go('/premium'))));
                        return;
                      }
                      ref.read(lastPassedProvider.notifier).state = null;
                      ref
                          .read(discoveryControllerProvider.notifier)
                          .restoreProfile(passed);
                    }),
              if (failed || waiting > 0)
                Tooltip(
                    message: failed
                        ? l.discoveryIncomingRetry
                        : l.discoveryIncomingTitle,
                    excludeFromSemantics: true,
                    child: Semantics(
                        label: failed
                            ? l.discoveryIncomingUnavailable
                            : l.discoveryIncomingSemantic(summary!.likes,
                                summary.specialInterests, summary.isEmpty),
                        child: TextButton.icon(
                            style: TextButton.styleFrom(
                                foregroundColor: color,
                                backgroundColor: color.withValues(alpha: .12),
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 16)),
                            onPressed: failed ? onRetry : onIncoming,
                            icon: Icon(
                                failed
                                    ? Icons.refresh_rounded
                                    : Icons.favorite_rounded,
                                size: 20),
                            label: ExcludeSemantics(
                                child: Text(failed ? '' : '$waiting',
                                    style: style))))),
              IconButton(
                  onPressed: () => context.push('/discovery/filters'),
                  tooltip: [
                    l.discoveryFilters(filters),
                    if (trip != null) l.tripOn(turkishCities[trip.city]!)
                  ].join('. '),
                  color: color,
                  icon: Badge(
                      isLabelVisible: filters > 0,
                      // The button's own name already says the number.
                      label: ExcludeSemantics(child: Text('$filters')),
                      backgroundColor: color,
                      textColor: ThemeData.estimateBrightnessForColor(color) ==
                              Brightness.dark
                          ? Colors.white
                          : NoxPalette.ground,
                      child: Icon(trip == null
                          ? Icons.tune_rounded
                          : Icons.travel_explore_rounded))),
            ])));
  }
}

/// Says openly that this person paid to come first.
class _BoostedTag extends StatelessWidget {
  const _BoostedTag(this.tone);
  final NoxTone tone;
  @override
  Widget build(BuildContext context) => IgnorePointer(
      child: ExcludeSemantics(
          child: DecoratedBox(
              decoration: ShapeDecoration(
                  color: tone.ink, shape: const StadiumBorder()),
              child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.bolt_rounded, size: 16, color: tone.slab),
                    const SizedBox(width: 4),
                    Text(AppLocalizations.of(context).discoveryBoosted,
                        style: NoxType.style(800, size: 13, color: tone.slab)),
                  ])))));
}

class _Deck extends ConsumerStatefulWidget {
  const _Deck(
      {required this.person,
      required this.next,
      required this.mine,
      required this.header,
      required this.onPass,
      required this.onLike,
      required this.onSpecialInterest});
  final PublicProfile person;
  final PublicProfile? next;
  final UserProfile? mine;
  final Widget Function(Color color) header;
  final Future<bool> Function() onPass, onLike;
  final VoidCallback onSpecialInterest;

  static const _round = BorderRadius.vertical(bottom: Radius.circular(40));

  @override
  ConsumerState<_Deck> createState() => _DeckState();
}

class _DeckState extends ConsumerState<_Deck> {
  /// Side the answered card leaves to: left for a pass, right for interest.
  int _exit = -1;
  bool _busy = false;

  /// An undone pass puts its card straight on top; nobody leaves.
  bool _restored = false;

  @override
  void didUpdateWidget(_Deck old) {
    super.didUpdateWidget(old);
    if (old.person.uid != widget.person.uid) {
      _restored = old.person.uid == widget.next?.uid;
    }
  }

  Future<bool> _answer(int side) async {
    if (_busy) return false;
    _busy = true;
    _exit = side;
    try {
      return await (side < 0 ? widget.onPass() : widget.onLike());
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final person = widget.person, next = widget.next;
    final tone = noxToneOf(person.uid);
    // Without a photo to show, the character stands in.
    bool hasPhoto(PublicProfile p) =>
        p.photo && !ref.watch(discoveryPhotoProvider(p.uid)).hasError;
    final onPhoto = hasPhoto(person);
    final still = MediaQuery.disableAnimationsOf(context);
    final large = MediaQuery.textScalerOf(context).scale(10) > 14;
    final actions = Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
        child: _Actions(
            wrap: large,
            onPass: () => _answer(-1),
            onLike: () => _answer(1),
            onSpecialInterest: () {
              _exit = 1;
              widget.onSpecialInterest();
            }));
    final cards = Padding(
        padding: EdgeInsets.only(bottom: next == null ? 0 : 14),
        child: Stack(fit: StackFit.expand, clipBehavior: Clip.none, children: [
          if (next != null)
            // The next person waits underneath and shows while dragging.
            Positioned.fill(
                bottom: -14,
                child: ExcludeSemantics(
                    child: IgnorePointer(
                        child: RepaintBoundary(
                            child: hasPhoto(next)
                                ? _PhotoCard(
                                    key: ValueKey('next-${next.uid}'),
                                    profile: next,
                                    mine: widget.mine,
                                    live: false)
                                : _PersonCard(
                                    key: ValueKey('next-${next.uid}'),
                                    profile: next,
                                    mine: widget.mine))))),
          AnimatedSwitcher(
              duration:
                  still ? Duration.zero : const Duration(milliseconds: 460),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              layoutBuilder: (current, previous) => Stack(
                      fit: StackFit.expand,
                      clipBehavior: Clip.none,
                      // The answered card leaves on top of the next one.
                      children: [
                        if (current != null) current,
                        if (!_restored) ...previous
                      ]),
              transitionBuilder: (child, animation) =>
                  child.key == ValueKey(person.uid)
                      ? child
                      : IgnorePointer(
                          child: AnimatedBuilder(
                              animation: animation,
                              builder: (context, child) {
                                final gone = (1 - animation.value) * _exit;
                                return FractionalTranslation(
                                    translation: Offset(gone * 1.25, 0),
                                    child: Transform.rotate(
                                        angle: gone * .24,
                                        alignment: Alignment.bottomCenter,
                                        child: child));
                              },
                              child: child)),
              child: _SwipeCard(
                  key: ValueKey(person.uid),
                  profile: person,
                  mine: widget.mine,
                  photo: onPhoto,
                  onSwipe: _answer)),
          Align(
              alignment: Alignment.topCenter,
              child: SafeArea(
                  bottom: false,
                  child: widget.header(onPhoto ? Colors.white : tone.ink))),
        ]));
    return AnnotatedRegion<SystemUiOverlayStyle>(
        value: onPhoto ||
                ThemeData.estimateBrightnessForColor(tone.slab) ==
                    Brightness.dark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
        child: Semantics(
            label: l.discoveryTitle,
            container: true,
            explicitChildNodes: true,
            child: LayoutBuilder(
                builder: (context, box) => box.maxHeight < 540 || large
                    // Short screens and large text scroll instead of squeezing.
                    ? ListView(padding: EdgeInsets.zero, children: [
                        SizedBox(
                            height: math.max(
                                large ? 860 : 500, box.maxHeight * .78),
                            child: cards),
                        actions
                      ])
                    : Column(children: [Expanded(child: cards), actions]))));
  }
}

/// The top card follows the finger. Past the edge, letting go answers; a
/// failed answer brings the card back.
class _SwipeCard extends StatefulWidget {
  const _SwipeCard(
      {super.key,
      required this.profile,
      required this.mine,
      required this.photo,
      required this.onSwipe});
  final PublicProfile profile;
  final bool photo;
  final UserProfile? mine;
  final Future<bool> Function(int side) onSwipe;

  @override
  State<_SwipeCard> createState() => _SwipeCardState();
}

class _SwipeCardState extends State<_SwipeCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _offset =
      AnimationController.unbounded(vsync: this, value: 0);
  bool _sending = false;
  String? _picked;

  /// Share of the width that counts as an answer.
  static const _threshold = .28;

  @override
  void dispose() {
    _offset.dispose();
    super.dispose();
  }

  Future<void> _release(double width, double velocity) async {
    final x = _offset.value;
    final flung = velocity.abs() > 800 && velocity.sign == x.sign;
    if (x == 0 || (x.abs() < width * _threshold && !flung)) return _return();
    _sending = true;
    final sent = await widget.onSwipe(x < 0 ? -1 : 1);
    if (!mounted) return;
    _sending = false;
    if (!sent) await _return();
  }

  Future<void> _return() async {
    if (MediaQuery.disableAnimationsOf(context)) {
      _offset.value = 0;
      return;
    }
    await _offset
        .animateTo(0,
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic)
        .orCancel
        .catchError((Object _) {});
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final width = box.maxWidth;
        return GestureDetector(
            onHorizontalDragUpdate: (details) {
              if (!_sending) _offset.value += details.primaryDelta ?? 0;
            },
            onHorizontalDragEnd: (details) {
              if (!_sending) _release(width, details.primaryVelocity ?? 0);
            },
            onHorizontalDragCancel: () {
              if (!_sending) _return();
            },
            child: AnimatedBuilder(
                animation: _offset,
                builder: (context, _) {
                  final share = _offset.value / width;
                  final pull = (share / _threshold).clamp(-1.0, 1.0);
                  return Transform.translate(
                      offset: Offset(_offset.value, 0),
                      child: Transform.rotate(
                          angle: share * .16,
                          alignment: Alignment.bottomCenter,
                          child: Stack(fit: StackFit.expand, children: [
                            // Two people can share a colour; a dark rim keeps
                            // the moving card apart from the waiting one.
                            const DecoratedBox(
                                decoration: BoxDecoration(
                                    borderRadius: _Deck._round,
                                    boxShadow: [
                                  BoxShadow(
                                      color: NoxPalette.ground, spreadRadius: 5)
                                ])),
                            if (widget.photo)
                              _PhotoCard(
                                  profile: widget.profile, mine: widget.mine)
                            else
                              _PersonCard(
                                  profile: widget.profile,
                                  mine: widget.mine,
                                  gaze: pull,
                                  live: true,
                                  picked: _picked,
                                  onPick: (option) =>
                                      setState(() => _picked = option)),
                            if (pull != 0)
                              Align(
                                  alignment:
                                      Alignment(pull > 0 ? -.82 : .82, -.58),
                                  child: _Stamp(pull: pull)),
                          ])));
                }));
      });
}

/// Says what letting go will do.
class _Stamp extends StatelessWidget {
  const _Stamp({required this.pull});
  final double pull;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final like = pull > 0;
    return ExcludeSemantics(
        child: IgnorePointer(
            child: Opacity(
                opacity: pull.abs(),
                child: Transform.rotate(
                    angle: like ? -.14 : .14,
                    child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 20, vertical: 10),
                        decoration: ShapeDecoration(
                            color: like ? Colors.white : NoxPalette.ground,
                            shape: const StadiumBorder()),
                        child: Text(like ? l.discoveryLike : l.discoveryPass,
                            textScaler: TextScaler.noScaling,
                            style: NoxType.display(30,
                                color: like
                                    ? NoxPalette.ground
                                    : Colors.white)))))));
  }
}

class _PersonCard extends StatelessWidget {
  const _PersonCard(
      {super.key,
      required this.profile,
      required this.mine,
      this.gaze = 0,
      this.live = false,
      this.picked,
      this.onPick});
  final PublicProfile profile;
  final UserProfile? mine;
  final double gaze;
  final bool live;

  /// The option the viewer guessed, if any.
  final String? picked;
  final ValueChanged<String>? onPick;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final tone = noxToneOf(profile.uid);
    final alias = profile.nameOr(l.isTurkish);
    final text = memberPosterText(l, profile);
    final common = commonGround(mine, profile).length;
    final guess = guessAbout(profile);
    final reasons = swipeReasons(mine, profile, guess);
    void open() => Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => PublicProfileDetailPage(profile: profile)));
    final person = Semantics(
        container: true,
        button: true,
        label:
            '$text ${l.discoverySemantic(alias, profile.age, profile.placeOr(l.isTurkish), [
              if (profile.verified) l.verifiedLabel,
              if (profile.boosted) l.discoveryBoosted,
              if (common > 0) l.discoveryCommonGround(common)
            ])}',
        onTap: open,
        excludeSemantics: true,
        child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: open,
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                      child: MemberFace(
                          uid: profile.uid,
                          avatar: profile.avatar,
                          text: text,
                          gaze: gaze,
                          live: live,
                          guessed: picked == null || guess == null
                              ? null
                              : picked == guess.answer)),
                  const SizedBox(height: 14),
                  MediaQuery.withClampedTextScaling(
                      maxScaleFactor: 1.6,
                      child: Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.end,
                          spacing: 12,
                          runSpacing: 4,
                          children: [
                            NoxName(
                                '$alias${profile.age == null ? '' : ', ${profile.age}'}',
                                verified: profile.verified,
                                style: NoxType.style(800,
                                    width: 112,
                                    size: 20,
                                    height: 1.2,
                                    color: tone.ink)),
                            Text(
                                [
                                  if (profile.placeOr(l.isTurkish)
                                      case final place?)
                                    place,
                                  if (common > 0)
                                    l.discoveryCommonGround(common)
                                ].join('\n'),
                                style: NoxType.style(600,
                                    size: 16, height: 1.3, color: tone.ink)),
                          ])),
                ])));
    return NoxSlab(
        tone: tone,
        radius: _Deck._round,
        padding: EdgeInsets.zero,
        child: SafeArea(
            bottom: false,
            child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 66, 20, 20),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                          child: profile.boosted
                              ? Stack(fit: StackFit.expand, children: [
                                  person,
                                  Align(
                                      alignment: Alignment.topLeft,
                                      child: _BoostedTag(tone))
                                ])
                              : person),
                      if (guess != null ||
                          reasons.together != null ||
                          reasons.apart != null) ...[
                        const SizedBox(height: 14),
                        MediaQuery.withClampedTextScaling(
                            maxScaleFactor: 1.6,
                            child: _GuessPanel(
                                tone: tone,
                                guess: guess,
                                reasons: reasons,
                                answered: guess == null || picked != null,
                                result: picked == guess?.answer
                                    ? l.guessRight
                                    : l.guessWrong,
                                onPick: onPick)),
                      ],
                    ]))));
  }
}

/// The card of someone whose photo opens by guessing: frosted at first, half
/// clear after a miss, open after two guesses at most.
class _PhotoCard extends ConsumerStatefulWidget {
  const _PhotoCard(
      {super.key, required this.profile, required this.mine, this.live = true});
  final PublicProfile profile;
  final UserProfile? mine;

  /// The waiting card underneath takes no guesses and says nothing.
  final bool live;

  @override
  ConsumerState<_PhotoCard> createState() => _PhotoCardState();
}

class _PhotoCardState extends ConsumerState<_PhotoCard> {
  bool _sending = false;

  Future<void> _ask(
      Future<bool> Function(DiscoveryPhotoController photo) ask) async {
    if (_sending) return;
    final messenger = ScaffoldMessenger.of(context);
    final failed = AppLocalizations.of(context).guessFailed;
    setState(() => _sending = true);
    final sent = await ask(
        ref.read(discoveryPhotoProvider(widget.profile.uid).notifier));
    if (!mounted) return;
    setState(() => _sending = false);
    if (!sent) messenger.showSnackBar(SnackBar(content: Text(failed)));
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final profile = widget.profile;
    final tone = noxToneOf(profile.uid);
    final photo = ref.watch(discoveryPhotoProvider(profile.uid)).valueOrNull;
    final open = photo?.open ?? false;
    final missed = photo?.missed ?? const <String>[];
    final alias = profile.nameOr(l.isTurkish);
    final text = memberPosterText(l, profile);
    final common = commonGround(widget.mine, profile).length;
    final guess = guessAbout(profile);
    final reasons = swipeReasons(widget.mine, profile, guess);
    void show() => Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => PublicProfileDetailPage(profile: profile)));
    final picture = Stack(fit: StackFit.expand, children: [
      AnimatedSwitcher(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 900),
          switchInCurve: const Interval(.15, 1, curve: Curves.easeInOut),
          // The frost stays underneath until the clearer picture covers it.
          switchOutCurve: const Threshold(0),
          layoutBuilder: (current, previous) => Stack(
              fit: StackFit.expand,
              children: [...previous, if (current != null) current]),
          child: photo == null
              ? const SizedBox.expand()
              : Image.memory(photo.bytes,
                  key: ValueKey(photo.clarity),
                  fit: BoxFit.cover,
                  // Faces sit in the upper half of a portrait.
                  alignment: const Alignment(0, -.5),
                  filterQuality: FilterQuality.medium,
                  excludeFromSemantics: true,
                  errorBuilder: (_, __, ___) => const SizedBox.expand())),
      const DecoratedBox(
          decoration: BoxDecoration(
              gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [
            0,
            .24,
            .45,
            1
          ],
                  colors: [
            Color(0x99160B12),
            Color(0x00160B12),
            Color(0x00160B12),
            Color(0xE6160B12)
          ]))),
      Padding(
          padding: const EdgeInsets.fromLTRB(20, 66, 20, 18),
          child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.4,
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (profile.boosted) _BoostedTag(tone),
                    const Spacer(),
                    Text(text,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: NoxType.display(28, color: Colors.white)),
                    const SizedBox(height: 10),
                    NoxName(
                        '$alias${profile.age == null ? '' : ', ${profile.age}'}',
                        verified: profile.verified,
                        style: NoxType.style(800,
                            width: 112,
                            size: 20,
                            height: 1.2,
                            color: Colors.white)),
                    if (profile.placeOr(l.isTurkish) != null || common > 0)
                      Text(
                          [
                            if (profile.placeOr(l.isTurkish) case final place?)
                              place,
                            if (common > 0) l.discoveryCommonGround(common)
                          ].join(' · '),
                          style: NoxType.style(600,
                              size: 15, height: 1.35, color: Colors.white)),
                  ]))),
    ]);
    return ClipRRect(
        borderRadius: _Deck._round,
        child: ColoredBox(
            color: tone.slab,
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                      child: Semantics(
                          container: true,
                          button: true,
                          label:
                              '$text ${l.discoverySemantic(alias, profile.age, profile.placeOr(l.isTurkish), [
                                if (photo != null)
                                  l.photoState(photo.clarity.name),
                                if (profile.verified) l.verifiedLabel,
                                if (profile.boosted) l.discoveryBoosted,
                                if (common > 0) l.discoveryCommonGround(common)
                              ])}',
                          onTap: show,
                          excludeSemantics: true,
                          child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: show,
                              child: picture))),
                  if (guess != null ||
                      !open ||
                      reasons.together != null ||
                      reasons.apart != null)
                    Padding(
                        padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
                        child: MediaQuery.withClampedTextScaling(
                            maxScaleFactor: 1.6,
                            child: _GuessPanel(
                                tone: tone,
                                guess: guess,
                                reasons: reasons,
                                answered: open,
                                hint:
                                    missed.isEmpty ? l.guessHint : l.guessAgain,
                                result: photo?.first ?? false
                                    ? l.guessFirst
                                    : missed.length < 2
                                        ? l.guessSecond
                                        : l.guessWrong,
                                missed: missed,
                                onPick: photo == null ||
                                        _sending ||
                                        !widget.live
                                    ? null
                                    : (option) => _ask((photo) => photo.guess(
                                        guess!.question.name, option)),
                                onOpen: photo == null ||
                                        _sending ||
                                        !widget.live
                                    ? null
                                    : () => _ask((photo) => photo.open())))),
                ])));
  }
}

/// The character's question; a guess turns it into the answer and the reasons
/// to swipe. Both sides share one height, so the card never jumps.
class _GuessPanel extends StatelessWidget {
  const _GuessPanel(
      {required this.tone,
      required this.guess,
      required this.reasons,
      required this.answered,
      required this.result,
      required this.onPick,
      this.hint,
      this.missed = const [],
      this.onOpen});
  final NoxTone tone;
  final MemberGuess? guess;
  final SwipeReasons reasons;

  /// Shows the answer and the reasons instead of the question.
  final bool answered;

  /// What stands over the answer.
  final String result;

  /// A line under the question, and options already tried and gone.
  final String? hint;
  final List<String> missed;
  final ValueChanged<String>? onPick;

  /// Stands in for the question when there is nothing to guess.
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final guess = this.guess;
    final title = NoxType.style(800, size: 18, height: 1.15, color: tone.ink);
    // Narrow phones keep each reason on one line, which leaves the face room.
    final narrow = MediaQuery.sizeOf(context).width < 380;
    final small = narrow ? 13.5 : 15.0;
    final body = NoxType.style(600, size: small, height: 1.3, color: tone.ink);
    final together = reasons.together, apart = reasons.apart;
    Widget reason(String label, String text) => Padding(
        padding: EdgeInsets.only(top: narrow ? 4 : 8),
        child: Text.rich(TextSpan(children: [
          TextSpan(
              text: '$label  ',
              style: NoxType.style(800, size: small, color: tone.punch)),
          TextSpan(text: text),
        ], style: body)));
    final answer = Semantics(
        liveRegion: answered,
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (guess != null) ...[
                Text(result, style: title),
                const SizedBox(height: 4),
                Text.rich(TextSpan(children: [
                  TextSpan(text: '${l.guessQuestion(guess.question.name)} '),
                  TextSpan(
                      text: l.profileOption(guess.answer),
                      style: NoxType.style(900, size: small, color: tone.ink)),
                ], style: body)),
              ],
              if (together != null)
                reason(l.reasonTogether,
                    l.reasonShared(together.$1.name, together.$2)),
              if (apart != null)
                reason(l.reasonApart,
                    l.reasonDiffers(apart.$1.name, apart.$2, apart.$3)),
            ]));
    return DecoratedBox(
        decoration: BoxDecoration(
            color: tone.ink.withValues(alpha: .12),
            borderRadius: BorderRadius.circular(24)),
        child: Padding(
            padding: EdgeInsets.all(narrow ? 12 : 15),
            child: IndexedStack(
                index: answered ? 1 : 0,
                alignment: Alignment.centerLeft,
                children: [
                  if (guess != null)
                    Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(l.guessQuestion(guess.question.name),
                              style: title),
                          if (hint != null)
                            Semantics(
                                liveRegion: missed.isNotEmpty,
                                child: Padding(
                                    padding: const EdgeInsets.only(top: 3),
                                    child: Text(hint!, style: body))),
                          const SizedBox(height: 10),
                          Wrap(spacing: 7, runSpacing: 7, children: [
                            for (final option in guess.options)
                              _Option(
                                  tone: tone,
                                  text: l.profileOption(option),
                                  gone: missed.contains(option),
                                  onPressed: onPick == null
                                      ? null
                                      : () => onPick!(option))
                          ]),
                        ])
                  else if (!answered)
                    _Option(tone: tone, text: l.photoShow, onPressed: onOpen)
                  else
                    const SizedBox.shrink(),
                  answer,
                ])));
  }
}

class _Option extends StatelessWidget {
  const _Option(
      {required this.tone,
      required this.text,
      required this.onPressed,
      this.gone = false});
  final NoxTone tone;
  final String text;
  final bool gone;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => FilledButton(
      style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 15),
          backgroundColor: tone.ink,
          foregroundColor: tone.slab,
          // A guess on its way keeps its looks; a tried option steps back.
          disabledBackgroundColor:
              gone ? tone.ink.withValues(alpha: .14) : tone.ink,
          disabledForegroundColor: gone ? tone.ink : tone.slab,
          textStyle: NoxType.style(700, size: 15)
              .copyWith(decoration: gone ? TextDecoration.lineThrough : null)),
      onPressed: gone ? null : onPressed,
      child: Text(text));
}

class _Actions extends StatelessWidget {
  const _Actions(
      {required this.wrap,
      required this.onPass,
      required this.onLike,
      required this.onSpecialInterest});
  final bool wrap;
  final VoidCallback onPass, onLike, onSpecialInterest;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final like = FilledButton(
        style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14)),
        onPressed: onLike,
        child: Text(l.discoveryLike, textAlign: TextAlign.center));
    final pass =
        OutlinedButton(onPressed: onPass, child: Text(l.discoveryPass));
    final special = IconButton.filled(
        onPressed: onSpecialInterest,
        tooltip: l.discoverySpecialInterest,
        style: IconButton.styleFrom(
            fixedSize: const Size(58, 58),
            backgroundColor: NoxPalette.lilac,
            foregroundColor: NoxPalette.ground),
        icon: const Icon(Icons.star_rounded, size: 28));
    return wrap
        ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            like,
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: pass),
              const SizedBox(width: 10),
              special
            ]),
          ])
        : Row(children: [
            pass,
            const SizedBox(width: 10),
            Expanded(child: like),
            const SizedBox(width: 10),
            special,
          ]);
  }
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
                  style: const TextStyle(color: NoxPalette.text)),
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
    final color = selected ? NoxPalette.ground : NoxPalette.text;
    return Semantics(
        button: true,
        selected: selected,
        excludeSemantics: true,
        label: l.discoveryReasonSelectionSemantics(reason, selected),
        child: Material(
            color: selected ? NoxPalette.lilac : NoxPalette.raised,
            borderRadius: BorderRadius.circular(24),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
                onTap: onTap,
                child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 14),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text(emoji),
                      const SizedBox(width: 8),
                      Flexible(
                          child: Text(l.discoverySpecialInterestReason(reason),
                              style:
                                  NoxType.style(600, size: 15, color: color)))
                    ])))));
  }
}

class _Skeleton extends StatelessWidget {
  const _Skeleton();
  @override
  Widget build(BuildContext context) => Container(
      height: 520,
      decoration: BoxDecoration(
          color: NoxPalette.card, borderRadius: BorderRadius.circular(40)));
}

class _Message extends StatelessWidget {
  const _Message(this.title, this.body, this.action, this.onAction);
  final String title, action;
  final String? body;
  final VoidCallback onAction;
  @override
  Widget build(BuildContext context) => NoxStatus(
      icon: Icons.explore_outlined,
      title: title,
      body: body,
      actionLabel: action,
      onAction: onAction,
      primary: true);
}
