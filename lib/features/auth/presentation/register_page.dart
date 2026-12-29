import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/nox_theme.dart';
import '../../../core/localization/app_localizations.dart';
import '../application/auth_controller.dart';
import '../domain/auth_user.dart';
import 'widgets/auth_scaffold.dart';
import 'widgets/email_register_form.dart';
import 'widgets/google_mark.dart';

class RegisterPage extends ConsumerStatefulWidget {
  const RegisterPage({super.key});

  @override
  ConsumerState<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends ConsumerState<RegisterPage> {
  bool _withEmail = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(authControllerProvider);
    ref.listen(authControllerProvider, (_, next) {
      if (next.status == AuthStatus.authenticated) context.go('/profile/setup');
      if (next.status == AuthStatus.verificationRequired) {
        context.go('/auth/verify-email');
      }
      if (next.status == AuthStatus.error) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.authError(next.errorCode))),
        );
      }
    });

    return AuthScaffold(
      title: l10n.register,
      onBack: () => context.go('/auth'),
      mode: AuthMode.register,
      onModeChanged: (mode) {
        if (mode == AuthMode.login) context.go('/auth/login');
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (ref.watch(googleSignInAvailableProvider))
            _RegisterMethod(
              icon: const GoogleMark(),
              label: l10n.continueWithGoogle,
              loading: state.isLoading,
              onPressed: () =>
                  ref.read(authControllerProvider.notifier).signInWithGoogle(),
            ),
          if (ref.watch(appleSignInAvailableProvider)) ...[
            const SizedBox(height: 12),
            _RegisterMethod(
              icon: const Icon(Icons.apple, color: Colors.white, size: 24),
              label: l10n.continueWithApple,
              loading: state.isLoading,
              onPressed: () =>
                  ref.read(authControllerProvider.notifier).signInWithApple(),
            ),
          ],
          const SizedBox(height: 12),
          if (_withEmail)
            EmailRegisterForm(
              loading: state.isLoading,
              onSubmit: (email, password) => ref
                  .read(authControllerProvider.notifier)
                  .register(email, password),
            )
          else ...[
            _RegisterMethod(
              icon: const Icon(Icons.mail_outline,
                  color: NoxPalette.text, size: 24),
              label: l10n.continueWithEmail,
              loading: state.isLoading,
              onPressed: () => setState(() => _withEmail = true),
            ),
            const SizedBox(height: 16),
            Text(l10n.ageRequirement,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall),
          ],
          const SizedBox(height: 16),
          Text(l10n.legalAcceptance,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall),
          Wrap(alignment: WrapAlignment.center, children: [
            TextButton(
                onPressed: () => context.push('/legal/terms'),
                child: Text(l10n.termsOfServiceTitle)),
            TextButton(
                onPressed: () => context.push('/legal/privacy'),
                child: Text(l10n.privacyPolicyTitle)),
          ]),
        ],
      ),
    );
  }
}

class _RegisterMethod extends StatelessWidget {
  const _RegisterMethod({
    required this.icon,
    required this.label,
    required this.loading,
    required this.onPressed,
  });

  final Widget icon;
  final String label;
  final bool loading;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => OutlinedButton(
        onPressed: loading ? null : onPressed,
        child: Row(children: [
          icon,
          const SizedBox(width: 12),
          Expanded(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(label, textAlign: TextAlign.center),
          ])),
          const SizedBox(width: 12),
          if (loading)
            const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: NoxPalette.text))
          else
            const SizedBox(width: 20),
        ]),
      );
}
