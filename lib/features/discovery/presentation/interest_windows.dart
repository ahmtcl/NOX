import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../core/widgets/nox_verified.dart';
import '../../../core/theme/nox_theme.dart';
import '../../../core/widgets/nox_avatar.dart';
import '../../../core/widgets/nox_emblem.dart';
import '../../auth/application/auth_controller.dart';
import '../../interest/application/incoming_interests_controller.dart';
import '../../interest/application/interest_controller.dart';
import '../../interest/domain/interaction.dart';
import '../domain/public_profile.dart';
import 'interest_answer.dart';
import 'member_poster.dart';
import 'public_profile_detail_page.dart';

/// The people interested in the member, each looking out of their own window.
/// With Deluxe a window opens on the person; otherwise only eyes show in the
/// dark, because the server sends no more than the number. Nobody, no row.
class InterestWindows extends ConsumerStatefulWidget {
  const InterestWindows({super.key});

  @override
  ConsumerState<InterestWindows> createState() => _InterestWindowsState();
}

class _InterestWindowsState extends ConsumerState<InterestWindows> {
  static const _most = 6;

  @override
  void initState() {
    super.initState();
    // Someone may have come since this was last on screen.
    final uid = ref.read(authControllerProvider).user?.id ?? '';
    final summary = incomingInterestSummaryProvider(uid);
    final stale = (
      summary: ref.exists(summary),
      people: ref.exists(incomingInterestsControllerProvider)
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (stale.summary) ref.invalidate(summary);
      if (stale.people) ref.invalidate(incomingInterestsControllerProvider);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    void all() => context.push('/discovery/interests');
    final List<Widget> windows;
    final String title;
    final open = ref.watch(incomingAccessProvider);
    if (open) {
      final state = ref.watch(incomingInterestsControllerProvider).valueOrNull;
      final items = state?.items ?? const [];
      if (items.isEmpty) return const SizedBox.shrink();
      title = l.windowsTitle;
      windows = [
        for (final (i, item) in items.indexed)
          _Window(
              key: ValueKey(item.profile.uid),
              order: i,
              tone: noxToneOf(item.profile.uid),
              special: _isSpecial(item),
              name: item.profile.nameOr(l.isTurkish),
              verified: item.profile.verified,
              label:
                  '${item.profile.nameOr(l.isTurkish)}. ${item.profile.verified ? '${l.verifiedLabel}. ' : ''}'
                  '${_isSpecial(item) ? l.discoverySpecialInterest : l.incomingLikeLabel}',
              onTap: () => _open(context, ref, item),
              child: NoxLiveAvatar(
                  uid: item.profile.uid, avatar: item.profile.avatar)),
        if (state!.hasMore) _More('…', l.windowsAll, all),
      ];
    } else {
      final uid = ref.watch(authControllerProvider).user?.id ?? '';
      final summary =
          ref.watch(incomingInterestSummaryProvider(uid)).valueOrNull;
      final count =
          summary == null ? 0 : summary.likes + summary.specialInterests;
      if (count == 0) return const SizedBox.shrink();
      title = l.windowsCount(count);
      windows = [
        for (var i = 0; i < math.min(count, _most); i++)
          _Window(
              key: ValueKey(i),
              order: i,
              tone: _dark,
              special: i < summary!.specialInterests,
              label: l.windowsHidden,
              onTap: all,
              child:
                  CustomPaint(size: Size.infinite, painter: _EyesInTheDark(i))),
        if (count > _most) _More('+${count - _most}', l.windowsAll, all),
      ];
    }
    return Padding(
        padding: const EdgeInsets.only(bottom: 20),
        child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.3,
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 8, 4),
                      child: Row(children: [
                        Expanded(
                            child: Text(title,
                                style:
                                    Theme.of(context).textTheme.titleMedium)),
                        TextButton(
                            onPressed: all,
                            child: Text(open ? l.windowsAll : l.windowsUnlock)),
                      ])),
                  SizedBox(
                      height: _Window.height,
                      child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          itemCount: windows.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 8),
                          itemBuilder: (_, i) => windows[i])),
                ])));
  }
}

const _dark = NoxTone(NoxPalette.card, NoxPalette.raised, NoxPalette.muted);

bool _isSpecial(IncomingInterest item) =>
    item.interaction.type == InteractionType.specialInterest;

/// An arch with a sill. Whoever is inside rises into view once.
class _Window extends StatelessWidget {
  const _Window(
      {super.key,
      required this.order,
      required this.tone,
      required this.special,
      required this.label,
      required this.onTap,
      required this.child,
      this.name,
      this.verified = false});
  final int order;
  final NoxTone tone;
  final bool special, verified;
  final String label;
  final String? name;
  final VoidCallback onTap;
  final Widget child;

  static const height = 148.0, _width = 98.0;
  static const _arch = BorderRadius.vertical(
      top: Radius.circular(_width / 2), bottom: Radius.circular(16));

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        onTap: onTap,
        child: SizedBox(
            width: _width,
            child: Stack(clipBehavior: Clip.none, children: [
              Positioned.fill(
                  child: Material(
                      color: tone.slab,
                      borderRadius: _arch,
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                          onTap: onTap,
                          child: Column(children: [
                            Expanded(
                                child: ClipRect(
                                    child: TweenAnimationBuilder<double>(
                                        tween:
                                            Tween(begin: still ? 0 : 1, end: 0),
                                        duration: Duration(
                                            milliseconds: still
                                                ? 1
                                                : 420 +
                                                    90 * math.min(order, 5)),
                                        curve: Curves.easeOutBack,
                                        builder: (_, away, child) =>
                                            FractionalTranslation(
                                                translation: Offset(0, away),
                                                child: child),
                                        child: Padding(
                                            padding: const EdgeInsets.fromLTRB(
                                                6, 16, 6, 0),
                                            child: child)))),
                            Container(
                                width: double.infinity,
                                height: name == null ? 14 : 34,
                                alignment: Alignment.center,
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 8),
                                color: tone.ink,
                                child: name == null
                                    ? null
                                    : NoxName(name!,
                                        verified: verified,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: NoxType.style(800,
                                            size: 14, color: tone.slab))),
                          ])))),
              if (special)
                Positioned(
                    top: 0,
                    right: 0,
                    child: IgnorePointer(
                        child: Container(
                            width: 30,
                            height: 30,
                            decoration: const BoxDecoration(
                                color: Colors.white, shape: BoxShape.circle),
                            child: const Icon(Icons.star_rounded,
                                size: 20, color: NoxPalette.tomato)))),
            ])));
  }
}

class _More extends StatelessWidget {
  const _More(this.text, this.label, this.onTap);
  final String text, label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: SizedBox(
          width: _Window._width,
          child: Material(
              color: NoxPalette.raised,
              borderRadius: _Window._arch,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                  onTap: onTap,
                  child: Center(
                      child: Text(text,
                          style:
                              NoxType.display(26, color: NoxPalette.text)))))));
}

/// A pair of eyes per window, each a little different. They are drawn from the
/// window's place in the row, never from a person.
class _EyesInTheDark extends CustomPainter {
  const _EyesInTheDark(this.order);
  final int order;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = const [11.0, 9.0, 12.0, 10.0][order % 4];
    final side = const [.4, -.4, 0.0][order % 3];
    final y = size.height * const [.55, .68, .48, .62][order % 4];
    for (final direction in const [-1, 1]) {
      final eye = Offset(size.width / 2 + direction * radius * 1.18, y);
      canvas
        ..drawCircle(eye, radius, Paint()..color = Colors.white)
        ..drawCircle(eye.translate(side * radius, radius * .08), radius * .48,
            Paint()..color = NoxPalette.ground);
    }
  }

  @override
  bool shouldRepaint(_EyesInTheDark old) => old.order != order;
}

/// Opens one window: the person, their sentence and the member's answer.
Future<void> _open(
    BuildContext context, WidgetRef ref, IncomingInterest item) async {
  final answer = await showModalBottomSheet<InteractionType>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: noxToneOf(item.profile.uid).slab,
      builder: (_) => _OpenWindow(item: item));
  if (answer != null && context.mounted) {
    await answerInterest(context, ref, item.profile, answer);
  }
}

class _OpenWindow extends StatelessWidget {
  const _OpenWindow({required this.item});
  final IncomingInterest item;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final PublicProfile p = item.profile;
    final tone = noxToneOf(p.uid);
    final reason = item.interaction.reason;
    return SafeArea(
        top: false,
        child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 16),
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                      _isSpecial(item)
                          ? '${l.discoverySpecialInterest}${reason == null ? '' : ' · ${l.discoverySpecialInterestReason(reason)}'}'
                          : l.windowsLikesYou,
                      style: NoxType.style(700, size: 16, color: tone.ink)),
                  if (item.interaction.guessedFirst) ...[
                    const SizedBox(height: 4),
                    Text(l.guessedYouFirst,
                        style: NoxType.style(800, size: 16, color: tone.punch)),
                  ],
                  const SizedBox(height: 12),
                  SizedBox(
                      height: 300,
                      child: MemberFace(
                          uid: p.uid,
                          avatar: p.avatar,
                          text: memberPosterText(l, p),
                          live: true)),
                  const SizedBox(height: 14),
                  NoxName(
                      verified: p.verified,
                      [
                        '${p.nameOr(l.isTurkish)}${p.age == null ? '' : ', ${p.age}'}',
                        if (p.placeOr(l.isTurkish) case final place?) place
                      ].join(' · '),
                      style: NoxType.style(800, size: 18, color: tone.ink)),
                  const SizedBox(height: 20),
                  FilledButton(
                      style: FilledButton.styleFrom(
                          backgroundColor: tone.ink,
                          foregroundColor: tone.slab),
                      onPressed: () =>
                          Navigator.pop(context, InteractionType.like),
                      child: Text(l.windowsLikeBack)),
                  const SizedBox(height: 4),
                  Row(children: [
                    Expanded(
                        child: TextButton(
                            style:
                                TextButton.styleFrom(foregroundColor: tone.ink),
                            onPressed: () =>
                                Navigator.pop(context, InteractionType.pass),
                            child: Text(l.discoveryPass))),
                    Expanded(
                        child: TextButton(
                            style:
                                TextButton.styleFrom(foregroundColor: tone.ink),
                            onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute<void>(
                                    builder: (_) =>
                                        PublicProfileDetailPage(profile: p))),
                            child: Text(l.windowsProfile))),
                  ]),
                ])));
  }
}
