import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/nox_emblem.dart';
import '../../../core/widgets/nox_ui.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/theme/nox_theme.dart';
import '../../auth/application/auth_controller.dart';
import '../../auth/domain/auth_user.dart';
import '../../onboarding/presentation/widgets/opening_theme.dart';
import '../../discovery/presentation/member_poster.dart';
import '../application/personal_profile_provider.dart';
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
                    child: ListView(
                        padding: const EdgeInsets.all(20),
                        children: children)))),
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

class _AnswerCard extends StatelessWidget {
  const _AnswerCard({required this.title, required this.answers});
  final String title;
  final List<String> answers;
  @override
  Widget build(BuildContext context) => NoxCard(
      margin: const EdgeInsets.only(bottom: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(title, style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 10),
        answers.isEmpty
            ? const Text('Yanıt verilmedi',
                style: TextStyle(color: NoxPalette.muted))
            : NoxTags(answers),
      ]));
}

class PersonalProfilePage extends ConsumerWidget {
  const PersonalProfilePage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final value = ref.watch(personalProfileProvider);
    final l = AppLocalizations.of(context);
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
                  final answers = profileAnswers(p);
                  return [
                    _OwnCard(profile: p),
                    if (p.bio?.isNotEmpty == true)
                      Padding(
                          padding: const EdgeInsets.only(top: 16),
                          child: Text(p.bio!,
                              style: const TextStyle(height: 1.45))),
                    const SizedBox(height: 24),
                    NoxMenu(items: [
                      (
                        Icons.edit_outlined,
                        'Profilini Düzenle',
                        () => context.push('/profile/edit')
                      ),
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
                        Icons.workspace_premium_outlined,
                        'Premium',
                        () => context.push('/premium')
                      ),
                    ]),
                    const SizedBox(height: 16),
                    ProfilePhotoSection(references: p.photoUrls ?? const []),
                    const SizedBox(height: 28),
                    Text('Seni anlatanlar',
                        style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 12),
                    if (p.birthDate != null)
                      ProfileInfoCard(
                          title: 'Doğum tarihi',
                          value: MaterialLocalizations.of(context)
                              .formatCompactDate(DateTime(p.birthDate!.year,
                                  p.birthDate!.month, p.birthDate!.day))),
                    if (p.gender != null)
                      ProfileInfoCard(
                          title: l.profileGenderLabel,
                          value: l.profileGender(p.gender!)),
                    for (var i = 0; i < profileQuestions.length; i++)
                      _AnswerCard(
                          title: l.profileQuestion(
                              profileQuestions[i].question.name),
                          answers: [...?answers[i]?.map(l.profileOption)]),
                    if (p.personalAnswer?.isNotEmpty == true)
                      ProfileInfoCard(
                          title: l.privateAnswerLabel,
                          value: p.personalAnswer!),
                  ];
                }));
  }
}

/// The member's own card, in the colour and words others meet.
class _OwnCard extends StatelessWidget {
  const _OwnCard({required this.profile});
  final UserProfile profile;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final tone = noxToneOf(profile.uid);
    final sentence = profile.sentence?.trim() ?? '';
    final name = profile.displayName ?? '';
    return NoxSlab(
        tone: tone,
        radius: BorderRadius.circular(40),
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(
              height: 360,
              child: MemberFace(
                  uid: profile.uid,
                  avatar: profile.avatar,
                  text: sentence.isEmpty ? l.sentenceMissing : sentence)),
          const SizedBox(height: 18),
          if (name.isNotEmpty)
            Text(name,
                style: NoxType.style(800,
                    width: 112, size: 20, height: 1.2, color: tone.ink)),
          if (profile.age != null || profile.city?.isNotEmpty == true)
            Text(
                [
                  if (profile.age != null) '${profile.age}',
                  if (profile.city?.isNotEmpty == true) profile.city!
                ].join(' · '),
                style:
                    NoxType.style(600, size: 15, height: 1.4, color: tone.ink)),
          if (sentence.isEmpty) ...[
            const SizedBox(height: 14),
            Builder(
                builder: (context) => FilledButton(
                    onPressed: () => context.push('/profile/edit'),
                    child: const Text('Sözünü Yaz'))),
          ],
        ]));
  }
}
