import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../core/theme/nox_theme.dart';
import '../../auth/application/auth_controller.dart';
import '../../auth/domain/auth_user.dart';
import '../../onboarding/presentation/widgets/opening_theme.dart';
import '../../splash/presentation/welcome_page.dart';
import '../application/personal_profile_provider.dart';
import '../domain/profile_setup_catalog.dart';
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
        appBar: AppBar(
            backgroundColor: WelcomePage.cream,
            foregroundColor: WelcomePage.navy,
            iconTheme: const IconThemeData(color: WelcomePage.navy),
            actionsIconTheme: const IconThemeData(color: WelcomePage.navy),
            title: Text(title,
                style: const TextStyle(fontFamily: NoxTypography.editorial)),
            actions: actions),
        body: Stack(children: [
          const Positioned.fill(child: WelcomeBackground()),
          SafeArea(
              child: Center(
                  child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 440),
                      child: ListView(
                          padding: const EdgeInsets.all(20),
                          children: children)))),
        ]),
      ));
}

class ProfileInfoCard extends StatelessWidget {
  const ProfileInfoCard({super.key, required this.title, required this.value});
  final String title, value;
  @override
  Widget build(BuildContext context) => Card(
      color: WelcomePage.cream.withValues(alpha: .92),
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: Padding(
          padding: const EdgeInsets.all(18),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 8),
            Text(value),
          ])));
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
                    const Center(
                        child: CircleAvatar(
                            radius: 44,
                            backgroundColor: Color(0xFFEDE9F1),
                            child: Icon(Icons.person_outline,
                                color: WelcomePage.navy,
                                size: 42,
                                semanticLabel: 'Profil simgesi'))),
                    const SizedBox(height: 24),
                    if (p.displayName?.isNotEmpty == true)
                      ProfileInfoCard(title: 'Ad', value: p.displayName!),
                    FilledButton(
                        onPressed: () => context.push('/profile/edit'),
                        child: const Text('Profilini Düzenle')),
                    TextButton.icon(
                        onPressed: () => context.push('/premium'),
                        icon: const Icon(Icons.workspace_premium_outlined),
                        label: const Text('Premium')),
                    const SizedBox(height: 12),
                    ProfilePhotoSection(references: p.photoUrls ?? const []),
                    const SizedBox(height: 24),
                    if (p.age != null)
                      ProfileInfoCard(title: 'Yaş', value: '${p.age}'),
                    if (p.birthDate != null)
                      ProfileInfoCard(
                          title: 'Doğum tarihi',
                          value:
                              '${p.birthDate!.day}.${p.birthDate!.month}.${p.birthDate!.year}'),
                    if (p.gender != null)
                      ProfileInfoCard(
                          title: l.profileGenderLabel,
                          value: l.profileGender(p.gender!)),
                    if (p.city?.isNotEmpty == true)
                      ProfileInfoCard(title: 'Şehir', value: p.city!),
                    if (p.bio?.isNotEmpty == true)
                      ProfileInfoCard(title: 'Hakkımda', value: p.bio!),
                    const SizedBox(height: 24),
                    for (var i = 0; i < profileQuestions.length; i++)
                      ProfileInfoCard(
                          title: l.profileQuestion(
                              profileQuestions[i].question.name),
                          value: answers[i]?.isNotEmpty == true
                              ? answers[i]!.map(l.profileOption).join(' · ')
                              : 'Yanıt verilmedi'),
                    ProfileInfoCard(
                        title: l.profilePersonalTitle,
                        value: p.personalAnswer?.isNotEmpty == true
                            ? p.personalAnswer!
                            : 'Yanıt verilmedi'),
                  ];
                }));
  }
}
