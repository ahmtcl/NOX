import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/widgets/nox_verified.dart';
import '../../../core/theme/nox_theme.dart';
import '../../../core/widgets/nox_emblem.dart';
import '../../../core/widgets/nox_poster.dart';
import '../../../core/widgets/nox_ui.dart';
import '../../auth/application/auth_controller.dart';
import '../../onboarding/presentation/widgets/opening_theme.dart';
import '../../safety/presentation/member_safety_actions.dart';
import '../application/profile_reveal_controller.dart';
import '../application/three_questions_controller.dart';
import '../domain/discovery_session.dart';
import '../domain/public_profile.dart';
import 'member_poster.dart';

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
                leading: const NoxBack(),
                title: const Text('Profil Açıldı'),
                actions: [
                  MemberSafetyActions(
                      otherUid: key.userUid == userAUid ? userBUid : userAUid,
                      canEndMatch: true)
                ]),
            body: NoxBackdrop(
                child: SingleChildScrollView(
                    child: denied
                        ? const NoxStatus(
                            icon: Icons.lock_outline_rounded,
                            title: 'Bu profile erişimin yok.')
                        : value.when(
                            loading: () => const Padding(
                                padding: EdgeInsets.all(40),
                                child:
                                    Center(child: CircularProgressIndicator())),
                            error: (_, __) => NoxStatus(
                                icon: Icons.cloud_off_rounded,
                                title: 'Profil açılamadı.',
                                actionLabel: 'Tekrar dene',
                                onAction: () => ref
                                    .invalidate(revealedProfileProvider(key))),
                            data: (data) => _Reveal(
                                // Opened once, a face stays open.
                                seen: ref
                                    .read(_openedFacesProvider)
                                    .contains(sessionId),
                                onOpened: () => ref
                                    .read(_openedFacesProvider)
                                    .add(sessionId),
                                photos: data.photos,
                                profile: data.profile,
                                onContinue: () {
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
                                }),
                          )))));
  }
}

/// Reveals already opened by hand since the app started, per account.
final _openedFacesProvider = Provider<Set<String>>((ref) {
  ref.watch(authControllerProvider.select((auth) => auth.user?.id));
  return {};
});

/// The sentence that started it all, with the person's photo behind its
/// letters. Dragging grows the letters until only the face is left.
class _Reveal extends StatefulWidget {
  const _Reveal(
      {required this.photos,
      required this.profile,
      required this.seen,
      required this.onOpened,
      required this.onContinue});
  final List<Uint8List> photos;
  final PublicProfile profile;
  final bool seen;
  final VoidCallback onOpened, onContinue;

  @override
  State<_Reveal> createState() => _RevealState();
}

class _RevealState extends State<_Reveal> with SingleTickerProviderStateMixin {
  late final AnimationController _progress;

  @override
  void initState() {
    super.initState();
    _progress = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1400),
        value: widget.seen || widget.photos.isEmpty ? 1 : 0)
      ..addListener(() {
        if (_progress.value == 1) widget.onOpened();
      });
  }

  int _page = 0;

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  void _drag(double value) => _progress.value = value > .97 ? 1 : value;

  void _open() => MediaQuery.disableAnimationsOf(context)
      ? _progress.value = 1
      : _progress.animateTo(1, curve: Curves.easeInOutCubic);

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final profile = widget.profile;
    final photos = widget.photos;
    final tone = noxToneOf(profile.uid);
    final screen = MediaQuery.sizeOf(context);
    final name = [
      profile.nameOr(l.isTurkish),
      if (profile.age != null) '${profile.age}'
    ].join(', ');
    final sentence = profile.sentence?.trim() ?? '';
    return AnimatedBuilder(
        animation: _progress,
        builder: (context, _) {
          final progress = _progress.value;
          final open = progress == 1;
          final named = ((progress - .78) / .22).clamp(0.0, 1.0);
          return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ClipRRect(
                    borderRadius: const BorderRadius.vertical(
                        bottom: Radius.circular(40)),
                    child: SizedBox(
                        height: (screen.height * .62).clamp(300.0, 680.0),
                        child: Stack(fit: StackFit.expand, children: [
                          if (photos.isEmpty)
                            ColoredBox(
                                color: tone.slab,
                                child: Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                        20, 24, 20, 130),
                                    child: NoxPoster(
                                        memberPosterText(l, profile),
                                        tone: tone)))
                          else
                            _Photos(
                                photos: photos,
                                enabled: open,
                                onPage: (page) => setState(() => _page = page)),
                          if (!open)
                            GestureDetector(
                                onHorizontalDragUpdate: (details) => _drag(
                                    (progress +
                                            (details.primaryDelta ?? 0) /
                                                screen.width)
                                        .clamp(0.0, 1.0)),
                                child: NoxPosterWindow(
                                    memberPosterText(l, profile),
                                    tone: tone,
                                    progress: progress,
                                    padding: const EdgeInsets.fromLTRB(
                                        20, 24, 20, 24))),
                          Align(
                              alignment: Alignment.bottomCenter,
                              child: IgnorePointer(
                                  child: Opacity(
                                      opacity: named,
                                      child: Container(
                                          width: double.infinity,
                                          padding: const EdgeInsets.fromLTRB(
                                              20, 70, 20, 18),
                                          decoration: photos.isEmpty
                                              ? null
                                              : const BoxDecoration(
                                                  gradient: LinearGradient(
                                                      begin:
                                                          Alignment.topCenter,
                                                      end: Alignment
                                                          .bottomCenter,
                                                      colors: [
                                                      Color(0x00170B12),
                                                      Color(0xD9170B12)
                                                    ])),
                                          child: Column(
                                              mainAxisSize: MainAxisSize.min,
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                FittedBox(
                                                    fit: BoxFit.scaleDown,
                                                    alignment:
                                                        Alignment.centerLeft,
                                                    child: NoxName(name,
                                                        verified:
                                                            profile.verified,
                                                        style: NoxType.display(
                                                            68,
                                                            width: 80,
                                                            color: photos
                                                                    .isEmpty
                                                                ? tone.ink
                                                                : Colors
                                                                    .white))),
                                                if (photos.isEmpty)
                                                  Text('Fotoğraf eklenmemiş.',
                                                      style: TextStyle(
                                                          color: tone.ink)),
                                                if (photos.length > 1)
                                                  _Dots(
                                                      page: _page,
                                                      count: photos.length),
                                              ]))))),
                        ]))),
                if (!open)
                  Padding(
                      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text('Harflerin arkasında biri var.',
                                style: Theme.of(context).textTheme.titleLarge),
                            const SizedBox(height: 6),
                            SliderTheme(
                                data: const SliderThemeData(
                                    trackHeight: 14,
                                    activeTrackColor: NoxPalette.lime,
                                    inactiveTrackColor: NoxPalette.raised,
                                    thumbColor: NoxPalette.lime,
                                    overlayColor: Color(0x33D9F26B),
                                    thumbShape: RoundSliderThumbShape(
                                        enabledThumbRadius: 19, elevation: 0)),
                                child: Slider(
                                    value: progress,
                                    semanticFormatterCallback: (value) =>
                                        'Yüzde ${(value * 100).round()} açık',
                                    onChanged: _drag)),
                            Align(
                                alignment: Alignment.centerLeft,
                                child: TextButton(
                                    onPressed: _open,
                                    child: const Text('Hemen Aç'))),
                          ])),
                Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Opacity(
                              opacity: named,
                              child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    if (photos.isNotEmpty &&
                                        sentence.isNotEmpty)
                                      Padding(
                                          padding:
                                              const EdgeInsets.only(bottom: 14),
                                          child: Text(sentence,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .headlineSmall)),
                                    if (profile.city != null)
                                      Row(children: [
                                        const Icon(Icons.location_on_outlined,
                                            size: 20, color: NoxPalette.muted),
                                        const SizedBox(width: 6),
                                        Expanded(
                                            child: Text(profile.city!,
                                                style: const TextStyle(
                                                    color: NoxPalette.muted,
                                                    fontSize: 16))),
                                      ]),
                                    if (profile.bio?.isNotEmpty == true)
                                      Padding(
                                          padding:
                                              const EdgeInsets.only(top: 14),
                                          child: Text(profile.bio!,
                                              style: const TextStyle(
                                                  fontSize: 16, height: 1.45))),
                                  ])),
                          const SizedBox(height: 24),
                          FilledButton(
                              onPressed: widget.onContinue,
                              child: const Text('Sohbete Devam Et')),
                        ])),
              ]);
        });
  }
}

class _Photos extends StatelessWidget {
  const _Photos(
      {required this.photos, required this.enabled, required this.onPage});
  final List<Uint8List> photos;
  final bool enabled;
  final ValueChanged<int> onPage;

  @override
  Widget build(BuildContext context) => PageView(
          physics: enabled ? null : const NeverScrollableScrollPhysics(),
          onPageChanged: onPage,
          children: [
            for (final photo in photos)
              Image.memory(photo,
                  fit: BoxFit.cover,
                  cacheWidth: 1024,
                  errorBuilder: (_, __, ___) => const ColoredBox(
                      color: NoxPalette.raised,
                      child: Center(child: Text('Fotoğraf açılamadı.'))))
          ]);
}

class _Dots extends StatelessWidget {
  const _Dots({required this.page, required this.count});
  final int page, count;

  @override
  Widget build(BuildContext context) => Semantics(
      label: 'Fotoğraf ${page + 1} / $count',
      child: Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Row(children: [
            for (var i = 0; i < count; i++)
              Container(
                  width: i == page ? 22 : 8,
                  height: 8,
                  margin: const EdgeInsets.only(right: 6),
                  decoration: ShapeDecoration(
                      shape: const StadiumBorder(),
                      color:
                          Colors.white.withValues(alpha: i == page ? 1 : .4))),
          ])));
}
