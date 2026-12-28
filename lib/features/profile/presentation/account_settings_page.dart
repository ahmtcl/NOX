import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/nox_theme.dart';
import '../../../core/widgets/nox_emblem.dart';
import '../../../core/widgets/nox_ui.dart';
import '../../auth/application/auth_controller.dart';
import '../../auth/domain/auth_user.dart';
import '../../discovery/application/discovery_controller.dart';
import '../../discovery/domain/anonymous_alias.dart';
import '../../match/application/match_controller.dart';
import '../../moderation/application/photo_review_controller.dart';
import '../../safety/application/safety_controller.dart';
import '../../safety/domain/safety_models.dart';
import '../../../core/localization/app_localizations.dart';
import '../../auth/domain/auth_failure.dart';
import '../application/profile_setup_controller.dart';
import '../../standing/application/standing_controller.dart';
import '../application/personal_profile_provider.dart';
import 'personal_profile_page.dart';

class AccountSettingsPage extends ConsumerWidget {
  const AccountSettingsPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(authControllerProvider, (_, next) {
      if (next.status == AuthStatus.error) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content:
                Text(AppLocalizations.of(context).authError(next.errorCode))));
      }
    });
    final auth = ref.watch(authControllerProvider);
    final reviewer = ref.watch(photoReviewerProvider).valueOrNull ?? false;
    return PersonalProfileFrame(title: 'Ayarlar', children: [
      if (auth.status == AuthStatus.authenticated) ...[
        ProfileInfoCard(
            title: 'Hesap bilgileri',
            value: auth.user!.email ?? 'E-posta bilgisi yok'),
        ProfileInfoCard(
            title: 'E-posta doğrulaması',
            value: auth.user!.emailVerified ? 'Doğrulandı' : 'Doğrulanmadı'),
        const SizedBox(height: 4),
        NoxMenu(items: [
          if (reviewer) ...[
            (
              Icons.flag_outlined,
              AppLocalizations.of(context).reportsTitle,
              () => context.push('/settings/reports')
            ),
            (
              Icons.manage_accounts_outlined,
              AppLocalizations.of(context).membersTitle,
              () => context.push('/settings/members')
            ),
            (
              Icons.photo_library_outlined,
              AppLocalizations.of(context).reviewTitle,
              () => context.push('/settings/photos')
            ),
            (
              Icons.how_to_reg_outlined,
              AppLocalizations.of(context).selfieReviewTitle,
              () => context.push('/settings/selfies')
            ),
          ],
          for (final (icon, title, path) in [
            (Icons.edit_outlined, 'Profilini Düzenle', '/profile/edit'),
            (
              Icons.shield_outlined,
              'Gizlilik ve Güvenlik',
              '/settings/privacy'
            ),
            (Icons.tune_rounded, 'Keşif Tercihleri', '/settings/discovery'),
            (
              Icons.visibility_outlined,
              AppLocalizations.of(context).presenceTitle,
              '/settings/visibility'
            ),
            (
              Icons.notifications_none_rounded,
              AppLocalizations.of(context).pushTitle,
              '/settings/notifications'
            ),
            (Icons.description_outlined, 'Kullanım Koşulları', '/legal/terms'),
            (Icons.lock_outline, 'Gizlilik Politikası', '/legal/privacy'),
          ])
            (icon, title, () => context.push(path)),
        ]),
        const SizedBox(height: 24),
        OutlinedButton(
            onPressed: () =>
                ref.read(authControllerProvider.notifier).signOut(),
            child: const Text('Çıkış yap')),
        const SizedBox(height: 8),
        TextButton(
            onPressed: () => showDeleteAccount(context),
            child: Text('Hesabımı sil',
                style: TextStyle(color: Theme.of(context).colorScheme.error))),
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

  Future<void> _unblock(
      BuildContext context, WidgetRef ref, String blocked) async {
    final messenger = ScaffoldMessenger.of(context);
    final uid = ref.read(authControllerProvider).user?.id;
    if (uid == null) return;
    final ok = await ref
        .read(safetyControllerProvider.notifier)
        .unblock(BlockedUser(blockerUid: uid, blockedUid: blocked));
    if (ok) {
      ref.invalidate(personalBlocksProvider);
      ref.invalidate(matchControllerProvider);
    }
    messenger.showSnackBar(SnackBar(
        content: Text(ok
            ? 'Engel kaldırıldı.'
            : 'Engel kaldırılamadı. Tekrar deneyebilirsin.')));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final known = ref.watch(blockedMembersProvider).valueOrNull ?? const {};
    final auth = ref.watch(authControllerProvider);
    final blocks = ref.watch(personalBlocksProvider);
    return PersonalProfileFrame(title: 'Gizlilik ve Güvenlik', children: [
      const ProfileInfoCard(
          title: 'Fotoğraf gizliliği',
          value:
              'Fotoğrafların, ikiniz de onaylayana kadar gizli kalır. Yalnızca sen izin verirsen ilk fotoğrafın Keşfet’te buzlu başlar ve tahmin edene açılır. Bu izni profilindeki fotoğraf bölümünden değiştirebilirsin.'),
      const SizedBox(height: 12),
      Text('Engellenen kullanıcılar',
          style: Theme.of(context).textTheme.titleLarge),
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
                ? [
                    const Text('Engellenen kullanıcı yok.',
                        style: TextStyle(color: NoxPalette.muted))
                  ]
                : [
                    for (final id in (ids.toList()..sort()))
                      NoxCard(
                          padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                          margin: const EdgeInsets.only(bottom: 10),
                          child: Row(children: [
                            NoxEmblem(
                                uid: id, avatar: known[id]?.avatar, size: 40),
                            const SizedBox(width: 14),
                            Expanded(
                                child: Wrap(
                                    alignment: WrapAlignment.spaceBetween,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                  Text(
                                      known[id]?.nameOr(true) ??
                                          anonymousAlias(id),
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyLarge),
                                  TextButton(
                                      onPressed: () =>
                                          _unblock(context, ref, id),
                                      child: const Text('Engeli kaldır')),
                                ])),
                          ]))
                  ]),
    ]);
  }
}

Future<void> showDeleteAccount(BuildContext context) => showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _DeleteAccountDialog());

class _DeleteAccountDialog extends ConsumerStatefulWidget {
  const _DeleteAccountDialog();
  @override
  ConsumerState<_DeleteAccountDialog> createState() =>
      _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends ConsumerState<_DeleteAccountDialog> {
  final _password = TextEditingController();
  late final bool _usesPassword =
      ref.read(accountRepositoryProvider).usesPassword;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    if (_busy) return;
    final l = AppLocalizations.of(context);
    final navigator = Navigator.of(context);
    // Signing out can close this dialog before the draft is cleared.
    final drafts = ref.read(profileSetupDraftStoreProvider);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(accountRepositoryProvider)
          .deleteAccount(password: _usesPassword ? _password.text : null);
      await drafts.clear();
      if (mounted) navigator.pop();
    } on AuthFailure catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = l.authError(error.code);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
      canPop: !_busy,
      child: AlertDialog(
          scrollable: true,
          title: const Text('Hesabını silmek istiyor musun?'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text(
                'Profilin, fotoğrafların, eşleşmelerin ve bütün sohbetlerin kalıcı olarak silinir. Bu işlem geri alınamaz.'),
            if (!ref.watch(accountRestrictedProvider)) ...[
              const SizedBox(height: 8),
              TextButton(
                  onPressed: _busy
                      ? null
                      : () {
                          final router = GoRouter.of(context);
                          Navigator.of(context).pop();
                          router.push('/settings/visibility');
                        },
                  child: Text(AppLocalizations.of(context).awayInstead)),
            ],
            if (_usesPassword) ...[
              const SizedBox(height: 16),
              TextField(
                  key: const Key('deleteAccountPassword'),
                  controller: _password,
                  enabled: !_busy,
                  obscureText: true,
                  autofillHints: const [AutofillHints.password],
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(labelText: 'Şifren')),
            ] else ...[
              const SizedBox(height: 16),
              const Text('Onaylamak için bir kez daha giriş yapman istenecek.'),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
          ]),
          actions: [
            TextButton(
                onPressed: _busy ? null : () => Navigator.of(context).pop(),
                child: const Text('Vazgeç')),
            FilledButton(
                onPressed: _busy || (_usesPassword && _password.text.isEmpty)
                    ? null
                    : _delete,
                child: Text(_busy ? 'Siliniyor…' : 'Kalıcı olarak sil')),
          ]));
}
