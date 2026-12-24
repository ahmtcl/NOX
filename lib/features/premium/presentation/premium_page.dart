import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/nox_theme.dart';
import '../../../core/widgets/nox_ui.dart';
import '../../auth/application/auth_controller.dart';
import '../../auth/domain/auth_user.dart';
import '../../interest/application/interest_controller.dart';
import '../../profile/presentation/personal_profile_page.dart';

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
      const SizedBox(height: 12),
      const Align(
          alignment: Alignment.centerLeft,
          child: NoxIconDisc(Icons.workspace_premium_rounded,
              size: 96, tone: NoxTone.lime)),
      const SizedBox(height: 20),
      NoxTitle('Premium'),
      const SizedBox(height: 8),
      const Text('Kimin ilgilendiğini gör, seninkini daha belirgin göster.',
          style: TextStyle(color: NoxPalette.muted, height: 1.45)),
      const SizedBox(height: 28),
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
      NoxCard(
          margin: const EdgeInsets.only(bottom: 12),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Mevcut Premium kapsamı',
                style: Theme.of(context).textTheme.titleSmall),
            for (final feature in const [
              'Özel İlgi',
              'Gelen ilgileri görüntüleme'
            ])
              Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Row(children: [
                    const Icon(Icons.check_circle_rounded,
                        size: 22, color: NoxPalette.lime),
                    const SizedBox(width: 12),
                    Expanded(child: Text(feature)),
                  ])),
          ])),
      const ProfileInfoCard(
          title: 'Satın alma durumu',
          value:
              'Premium henüz satışta değil. Satışa açıldığında buradan alabileceksin.'),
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
