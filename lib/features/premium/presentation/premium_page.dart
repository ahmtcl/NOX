import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../auth/application/auth_controller.dart';
import '../../auth/domain/auth_user.dart';
import '../../interest/application/interest_controller.dart';
import '../../profile/presentation/personal_profile_page.dart';
import '../../splash/presentation/welcome_page.dart';

// Presentation adapter only. The current gate is synchronous and defaults to
// false; there is no server entitlement or billing source to query.
final premiumPresentationProvider =
    FutureProvider.autoDispose<bool>((ref) async {
  final auth = ref.watch(authControllerProvider);
  if (auth.status != AuthStatus.authenticated) return false;
  return ref.watch(premiumStateProvider);
});

class PremiumPage extends ConsumerWidget {
  const PremiumPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final status = ref.watch(premiumPresentationProvider);
    return PersonalProfileFrame(title: 'Premium', children: [
      const SizedBox(height: 24),
      const Center(
          child: CircleAvatar(
              radius: 32,
              backgroundColor: Color(0xFFE3DFF0),
              child: Icon(Icons.workspace_premium,
                  color: WelcomePage.navy, size: 32))),
      const SizedBox(height: 24),
      const Text('Premium',
          textAlign: TextAlign.center,
          style: TextStyle(
              fontFamily: 'serif', color: WelcomePage.navy, fontSize: 32)),
      const SizedBox(height: 24),
      if (auth.status != AuthStatus.authenticated)
        const Text('Premium durumunu görmek için giriş yapmalısın.')
      else
        ...status.when(
            skipLoadingOnRefresh: false,
            skipLoadingOnReload: false,
            loading: () => [const Center(child: CircularProgressIndicator())],
            error: (_, __) => [
                  const Text('Premium durumu gösterilemedi.'),
                  TextButton(
                      onPressed: () =>
                          ref.invalidate(premiumPresentationProvider),
                      child: const Text('Tekrar dene'))
                ],
            data: (active) => [
                  ProfileInfoCard(
                      title: 'Uygulamadaki Premium erişimi',
                      value: active ? 'Etkin' : 'Etkin değil')
                ]),
      const ProfileInfoCard(
          title: 'Mevcut Premium kapsamı',
          value: 'Özel İlgi\nGelen ilgileri görüntüleme'),
      const ProfileInfoCard(
          title: 'Satın alma durumu',
          value:
              'Ödeme entegrasyonu ve sunucudan hesap hakkı doğrulaması henüz mevcut değil. Bu ekrandan satın alma yapılamaz.'),
      const ProfileInfoCard(
          title: 'Gizlilik',
          value:
              'Premium fotoğrafları erken açmaz. Karşılıklı profil açılması ve engelleme kuralları her hesap için geçerlidir.'),
      const SizedBox(height: 12),
      FilledButton(
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/profile');
            }
          },
          child: const Text('Geri dön')),
    ]);
  }
}
