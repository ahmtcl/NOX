import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../auth/application/auth_controller.dart';
import '../../auth/domain/auth_user.dart';
import '../../splash/presentation/welcome_page.dart';
import '../application/personal_profile_provider.dart';
import 'personal_profile_page.dart';

class AccountSettingsPage extends ConsumerWidget {
  const AccountSettingsPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    return PersonalProfileFrame(title: 'Ayarlar', children: [
      if (auth.status == AuthStatus.authenticated) ...[
        ProfileInfoCard(
            title: 'Hesap bilgileri',
            value: auth.user!.email ?? 'E-posta bilgisi yok'),
        ProfileInfoCard(
            title: 'E-posta doğrulaması',
            value: auth.user!.emailVerified ? 'Doğrulandı' : 'Doğrulanmadı'),
        Card(
            color: WelcomePage.cream,
            elevation: 0,
            child: ListTile(
                leading:
                    const Icon(Icons.edit_outlined, color: WelcomePage.navy),
                title: const Text('Profilini Düzenle'),
                trailing:
                    const Icon(Icons.chevron_right, color: WelcomePage.navy),
                onTap: () => context.push('/profile/edit'))),
        Card(
            color: WelcomePage.cream,
            elevation: 0,
            child: ListTile(
                leading:
                    const Icon(Icons.shield_outlined, color: WelcomePage.navy),
                title: const Text('Gizlilik ve Güvenlik'),
                trailing:
                    const Icon(Icons.chevron_right, color: WelcomePage.navy),
                onTap: () => context.push('/settings/privacy'))),
        const SizedBox(height: 24),
        FilledButton(
            onPressed: () =>
                ref.read(authControllerProvider.notifier).signOut(),
            child: const Text('Çıkış yap')),
      ] else if (auth.isLoading)
        const Center(child: CircularProgressIndicator())
      else ...[
        Text(auth.status == AuthStatus.error
            ? 'Hesap işlemi tamamlanamadı. Yeniden giriş yapabilirsin.'
            : 'Hesap için giriş yapmalısın.'),
        TextButton(
            onPressed: () => context.go('/auth/login'),
            child: const Text('Giriş yap')),
      ],
    ]);
  }
}

class PrivacySettingsPage extends ConsumerWidget {
  const PrivacySettingsPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final blocks = ref.watch(personalBlocksProvider);
    return PersonalProfileFrame(title: 'Gizlilik ve Güvenlik', children: [
      const ProfileInfoCard(
          title: 'Fotoğraf gizliliği',
          value:
              'Fotoğrafların karşılıklı profil açılması tamamlanmadan diğer kullanıcılara gösterilmez.'),
      const Text('Engellenen kullanıcılar'),
      const SizedBox(height: 12),
      if (auth.status != AuthStatus.authenticated)
        const Text('Giriş yapmalısın.')
      else
        ...blocks.when(
            skipLoadingOnRefresh: false,
            skipLoadingOnReload: false,
            loading: () => [const Center(child: CircularProgressIndicator())],
            error: (_, __) => [
                  const Text('Engellenen kullanıcılar yüklenemedi.'),
                  TextButton(
                      onPressed: () => ref.invalidate(personalBlocksProvider),
                      child: const Text('Tekrar dene'))
                ],
            data: (ids) => ids.isEmpty
                ? [const Text('Engellenen kullanıcı yok.')]
                : [
                    for (final id in (ids.toList()..sort()))
                      ProfileInfoCard(title: 'Engellenen kullanıcı', value: id)
                  ]),
    ]);
  }
}
