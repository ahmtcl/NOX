import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/nox_emblem.dart';
import '../../../core/widgets/nox_verified.dart';
import '../../../core/widgets/nox_ui.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/theme/nox_theme.dart';
import '../../auth/application/auth_controller.dart';
import '../../auth/domain/auth_user.dart';
import '../../onboarding/presentation/widgets/opening_theme.dart';
import '../../discovery/domain/member_avatar.dart';
import '../../discovery/presentation/member_poster.dart';
import '../../premium/presentation/packs.dart';
import '../../verification/application/verification_controller.dart';
import '../../verification/data/verification_api.dart';
import '../../verification/presentation/verification_page.dart';
import '../application/personal_profile_provider.dart';
import '../application/profile_photo_controller.dart';
import '../domain/profile_setup_catalog.dart';
import '../domain/user_profile.dart';
import 'profile_photo_section.dart';

class PersonalProfileFrame extends StatelessWidget {
  const PersonalProfileFrame(
      {super.key,
      required this.title,
      required this.children,
      this.actions = const []});
  final String title;
  final List<Widget> children, actions;
  @override
  Widget build(BuildContext context) => OpeningTheme(
          child: Scaffold(
        appBar: AppBar(title: Text(title), actions: actions),
        body: NoxBackdrop(
            child: Center(
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    // Laid out in full, so the end of the page never moves.
                    child: SingleChildScrollView(
                        physics: const ClampingScrollPhysics(),
                        padding: const EdgeInsets.all(20),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: children))))),
      ));
}

class ProfileInfoCard extends StatelessWidget {
  const ProfileInfoCard({super.key, required this.title, required this.value});
  final String title, value;
  @override
  Widget build(BuildContext context) => SizedBox(
      width: double.infinity,
      child: NoxCard(
          margin: const EdgeInsets.only(bottom: 12),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 6),
            Text(value,
                style: const TextStyle(color: NoxPalette.muted, height: 1.45)),
          ])));
}

class PersonalProfilePage extends ConsumerWidget {
  const PersonalProfilePage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final value = ref.watch(personalProfileProvider);
    return PersonalProfileFrame(
        title: 'Sen',
        actions: [
          IconButton(
              tooltip: 'Ayarlar',
              onPressed: () => context.push('/settings'),
              icon: const Icon(Icons.settings_outlined))
        ],
        children: auth.status != AuthStatus.authenticated
            ? [
                Text(auth.isLoading
                    ? 'Yükleniyor…'
                    : 'Profil için giriş yapmalısın.')
              ]
            : value.when(
                skipLoadingOnRefresh: false,
                skipLoadingOnReload: false,
                loading: () =>
                    [const Center(child: CircularProgressIndicator())],
                error: (_, __) => [
                      const Text('Profil yüklenemedi.'),
                      TextButton(
                          onPressed: () =>
                              ref.invalidate(personalProfileProvider),
                          child: const Text('Tekrar dene'))
                    ],
                data: (p) {
                  if (p == null)
                    return [
                      const Text('Henüz profil bilgisi yok.'),
                      FilledButton(
                          onPressed: () => context.push('/profile/setup'),
                          child: const Text('Profil oluştur'))
                    ];
                  final photos = p.photoUrls ?? const <String>[];
                  final sentence = p.sentence?.trim() ?? '';
                  return [
                    _OwnCard(profile: p),
                    if (photos.isNotEmpty && sentence.isNotEmpty)
                      Padding(
                          padding: const EdgeInsets.only(top: 18),
                          child: Text(sentence,
                              style:
                                  Theme.of(context).textTheme.headlineSmall)),
                    if (p.bio?.isNotEmpty == true)
                      Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Text(p.bio!,
                              style:
                                  const TextStyle(fontSize: 16, height: 1.45))),
                    const SizedBox(height: 18),
                    if (sentence.isEmpty) ...[
                      OutlinedButton.icon(
                          onPressed: () => context.push('/profile/edit'),
                          icon: const Icon(Icons.format_quote_rounded),
                          label: const Text('Sözünü Yaz')),
                      const SizedBox(height: 10),
                    ],
                    FilledButton.icon(
                        onPressed: () => context.push('/profile/edit'),
                        icon: const Icon(Icons.edit_outlined),
                        label: const Text('Profilini Düzenle')),
                    const SizedBox(height: 14),
                    ProfilePhotoSection(references: photos),
                    const SizedBox(height: 14),
                    _Answers(profile: p),
                    const SizedBox(height: 14),
                    NoxMenu(items: [
                      (
                        Icons.tune_rounded,
                        'Keşif Tercihleri',
                        () => context.push('/settings/discovery')
                      ),
                      (
                        Icons.shield_outlined,
                        'Gizlilik ve Güvenlik',
                        () => context.push('/settings/privacy')
                      ),
                      (
                        Icons.bolt_rounded,
                        'Öne Çık',
                        () => showBoostSheet(context)
                      ),
                      (
                        Icons.workspace_premium_outlined,
                        'Premium',
                        () => context.go('/premium')
                      ),
                    ]),
                  ];
                }));
  }
}

/// The setup answers in one card: a few at first, all of them on request.
class _Answers extends StatefulWidget {
  const _Answers({required this.profile});
  final UserProfile profile;

  @override
  State<_Answers> createState() => _AnswersState();
}

class _AnswersState extends State<_Answers> {
  static const _preview = 3;
  static const _unanswered = 'Yanıt verilmedi';
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final p = widget.profile;
    final born = p.birthDate;
    final answers = profileAnswers(p);
    final rows = [
      for (final (i, step) in profileQuestions.indexed)
        (
          l.profileQuestion(step.question.name),
          answers[i]?.isNotEmpty == true
              ? answers[i]!.map(l.profileOption).join(' · ')
              : _unanswered
        ),
      if (born != null)
        (
          'Doğum tarihi',
          MaterialLocalizations.of(context)
              .formatCompactDate(DateTime(born.year, born.month, born.day))
        ),
      if (p.gender != null) (l.profileGenderLabel, l.profileGender(p.gender!)),
      if (p.personalAnswer?.isNotEmpty == true)
        (l.privateAnswerLabel, p.personalAnswer!),
    ];
    return NoxCard(
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Seni anlatanlar', style: Theme.of(context).textTheme.titleLarge),
      for (final (title, value) in _open
          ? rows
          : rows.where((row) => row.$2 != _unanswered).take(_preview))
        Padding(
            padding: const EdgeInsets.only(top: 14),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title,
                  style:
                      const TextStyle(fontSize: 13, color: NoxPalette.muted)),
              const SizedBox(height: 3),
              Text(value, style: const TextStyle(fontSize: 16, height: 1.4)),
            ])),
      const SizedBox(height: 6),
      Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
              onPressed: () => setState(() => _open = !_open),
              child: Text(_open ? 'Daha Az Göster' : 'Tümünü Göster'))),
    ]));
  }
}

/// The member's own photos, or their figure while they have none.
class _OwnCard extends ConsumerWidget {
  const _OwnCard({required this.profile});
  final UserProfile profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final tone = noxToneOf(profile.uid);
    final sentence = profile.sentence?.trim() ?? '';
    final photos = profile.photoUrls ?? const <String>[];
    final avatar = avatarFor(profile.uid, profile.avatar, profile.gender);
    final name = profile.displayName ?? '';
    final details = [
      if (profile.age != null) '${profile.age}',
      if (profile.city?.isNotEmpty == true) profile.city!
    ].join(' · ');
    final about = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (name.isNotEmpty)
            NoxName(name,
                verified: ref.watch(verificationProvider).valueOrNull?.status ==
                    VerificationStatus.verified,
                style: NoxType.style(800,
                    width: 112,
                    size: photos.isEmpty ? 20 : 28,
                    height: 1.2,
                    color: photos.isEmpty ? tone.ink : Colors.white)),
          if (details.isNotEmpty)
            Text(details,
                style: NoxType.style(600,
                    size: 15,
                    height: 1.4,
                    color: photos.isEmpty ? tone.ink : Colors.white)),
        ]);
    if (photos.isNotEmpty) {
      return ClipRRect(
          borderRadius: BorderRadius.circular(40),
          child: SizedBox(
              height: 420,
              child: _OwnPhotos(
                  references: photos,
                  about: about,
                  emblem: Semantics(
                      label: 'Avatarın: ${l.avatarName(avatar)}',
                      child: NoxEmblem(
                          uid: profile.uid, avatar: avatar, size: 60)))));
    }
    return NoxSlab(
        tone: tone,
        radius: BorderRadius.circular(40),
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(
              height: 320,
              child: MemberFace(
                  uid: profile.uid,
                  avatar: avatar,
                  text: sentence.isEmpty ? l.sentenceMissing : sentence)),
          const SizedBox(height: 18),
          about,
        ]));
  }
}

class _OwnPhotos extends ConsumerStatefulWidget {
  const _OwnPhotos(
      {required this.references, required this.about, required this.emblem});
  final List<String> references;
  final Widget about, emblem;

  @override
  ConsumerState<_OwnPhotos> createState() => _OwnPhotosState();
}

class _OwnPhotosState extends ConsumerState<_OwnPhotos> {
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    const missing = Center(
        child: Icon(Icons.broken_image_outlined,
            size: 40, semanticLabel: 'Fotoğraf yüklenemedi'));
    final count = widget.references.length;
    final page = _page.clamp(0, count - 1);
    return Stack(fit: StackFit.expand, children: [
      const ColoredBox(color: NoxPalette.raised),
      PageView(
          onPageChanged: (value) => setState(() => _page = value),
          children: [
            for (final (index, reference) in widget.references.indexed)
              ref.watch(ownPhotoProvider(reference)).when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (_, __) => missing,
                  data: (bytes) => Image.memory(bytes,
                      fit: BoxFit.cover,
                      cacheWidth: 1080,
                      semanticLabel: '${index + 1}. fotoğrafın',
                      errorBuilder: (_, __, ___) => missing)),
          ]),
      const Align(
          alignment: Alignment.topLeft,
          child:
              Padding(padding: EdgeInsets.all(14), child: VerificationPill())),
      IgnorePointer(
          child: Align(
              alignment: Alignment.bottomCenter,
              child: Container(
                  decoration: const BoxDecoration(
                      gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.transparent, Color(0xE6000000)])),
                  padding: const EdgeInsets.fromLTRB(22, 56, 22, 20),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Expanded(child: widget.about),
                      const SizedBox(width: 12),
                      widget.emblem,
                    ]),
                    if (count > 1) ...[
                      const SizedBox(height: 14),
                      ExcludeSemantics(
                          child: NoxSteps(done: page + 1, total: count)),
                    ],
                  ])))),
    ]);
  }
}
