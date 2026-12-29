import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/localization/app_localizations.dart';
import '../application/auth_controller.dart';
import '../domain/auth_user.dart';
import 'auth_validators.dart';
import 'widgets/auth_scaffold.dart';
import 'widgets/auth_submit_button.dart';
import 'widgets/google_mark.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _loginKey = GlobalKey<FormState>();
  final _loginEmail = TextEditingController();
  final _loginPassword = TextEditingController();
  bool _obscure = true;

  @override
  void dispose() {
    _loginEmail.dispose();
    _loginPassword.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(authControllerProvider);
    ref.listen(authControllerProvider, (_, next) {
      if (next.status == AuthStatus.verificationRequired)
        context.go('/auth/verify-email');
      if (next.status == AuthStatus.authenticated) context.go('/profile/setup');
      if (next.status == AuthStatus.error) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.authError(next.errorCode))),
        );
      }
    });
    return AuthScaffold(
      title: l10n.login,
      onBack: () => context.go('/auth'),
      mode: AuthMode.login,
      onModeChanged: (value) {
        if (value == AuthMode.register) context.go('/auth/register');
      },
      child: _LoginForm(
        key: const ValueKey('login-form'),
        formKey: _loginKey,
        email: _loginEmail,
        password: _loginPassword,
        obscure: _obscure,
        loading: state.isLoading,
        toggle: () => setState(() => _obscure = !_obscure),
        submit: () {
          if (_loginKey.currentState!.validate()) {
            ref.read(authControllerProvider.notifier).signIn(
                  _loginEmail.text,
                  _loginPassword.text,
                );
          }
        },
      ),
    );
  }
}

class _LoginForm extends ConsumerWidget {
  const _LoginForm(
      {super.key,
      required this.formKey,
      required this.email,
      required this.password,
      required this.obscure,
      required this.loading,
      required this.toggle,
      required this.submit});
  final GlobalKey<FormState> formKey;
  final TextEditingController email, password;
  final bool obscure, loading;
  final VoidCallback toggle, submit;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final signInLabel = l.isTurkish ? 'Oturum Aç' : 'Sign in';
    return Form(
        key: formKey,
        child: Column(children: [
          AuthTextField(
              controller: email,
              label: l.email,
              autofillHints: const [AutofillHints.email],
              validator: (v) => emailValue(v, l)),
          const SizedBox(height: 14),
          AuthTextField(
              controller: password,
              label: l.password,
              autofillHints: const [AutofillHints.password],
              obscureText: obscure,
              onToggleVisibility: toggle,
              validator: (v) => requiredValue(v, l)),
          Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                  onPressed: () => context.go('/auth/forgot-password'),
                  child: Text(l.forgotPassword))),
          AuthSubmitButton(
              label: signInLabel, loading: loading, onPressed: submit),
          const SizedBox(height: 16),
          _SocialButtons(disabled: loading),
        ]));
  }
}

final _wide =
    OutlinedButton.styleFrom(minimumSize: const Size(double.infinity, 52));

class _SocialButtons extends ConsumerWidget {
  const _SocialButtons({required this.disabled});
  final bool disabled;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    return Column(children: [
      if (ref.watch(googleSignInAvailableProvider))
        OutlinedButton.icon(
            style: _wide,
            onPressed: disabled
                ? null
                : () => ref
                    .read(authControllerProvider.notifier)
                    .signInWithGoogle(),
            icon: const GoogleMark(),
            label: Text(l.continueWithGoogle)),
      if (ref.watch(appleSignInAvailableProvider)) ...[
        const SizedBox(height: 8),
        OutlinedButton.icon(
            style: _wide,
            onPressed: disabled
                ? null
                : () =>
                    ref.read(authControllerProvider.notifier).signInWithApple(),
            icon: const Icon(Icons.apple),
            label: Text(l.continueWithApple))
      ]
    ]);
  }
}
