import 'package:flutter/material.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/theme/nox_theme.dart';
import '../../../../core/widgets/nox_ui.dart';
import '../../../onboarding/presentation/widgets/opening_theme.dart';

enum AuthMode { login, register }

class AuthScaffold extends StatelessWidget {
  const AuthScaffold({
    super.key,
    required this.title,
    required this.child,
    this.mode,
    this.onModeChanged,
    this.onBack,
  });

  final String title;
  final Widget child;
  final AuthMode? mode;
  final ValueChanged<AuthMode>? onModeChanged;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final login = mode == AuthMode.login;
    return OpeningTheme(
        child: Scaffold(
            body: NoxBackdrop(
                child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      child: Center(
          child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Builder(
            builder: (context) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                          height: 48,
                          child: Row(children: [
                            if (onBack != null) BackButton(onPressed: onBack),
                            const Spacer(),
                            Text('NOX',
                                textScaler: TextScaler.noScaling,
                                style: NoxType.style(900,
                                    width: 125,
                                    size: 22,
                                    color: NoxPalette.text)),
                          ])),
                      const SizedBox(height: 32),
                      NoxTitle(title),
                      const SizedBox(height: 24),
                      child,
                      if (mode != null) ...[
                        const SizedBox(height: 20),
                        Wrap(
                            alignment: WrapAlignment.center,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(l10n.authSwitchPrompt(login: login)),
                              TextButton(
                                  onPressed: () => onModeChanged?.call(login
                                      ? AuthMode.register
                                      : AuthMode.login),
                                  child:
                                      Text(login ? l10n.register : l10n.login)),
                            ]),
                      ],
                    ])),
      )),
    ))));
  }
}

class AuthTextField extends StatelessWidget {
  const AuthTextField({
    super.key,
    required this.controller,
    required this.label,
    required this.autofillHints,
    this.obscureText = false,
    this.onToggleVisibility,
    this.validator,
  });

  final TextEditingController controller;
  final String label;
  final Iterable<String> autofillHints;
  final bool obscureText;
  final VoidCallback? onToggleVisibility;
  final String? Function(String?)? validator;

  @override
  Widget build(BuildContext context) => TextFormField(
        controller: controller,
        autofillHints: autofillHints,
        obscureText: obscureText,
        keyboardType: autofillHints.contains(AutofillHints.email)
            ? TextInputType.emailAddress
            : TextInputType.visiblePassword,
        textInputAction: TextInputAction.next,
        validator: validator,
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(
            autofillHints.contains(AutofillHints.email)
                ? Icons.mail_outline
                : Icons.lock_outline,
            size: 20,
          ),
          suffixIcon: onToggleVisibility == null
              ? null
              : IconButton(
                  tooltip: AppLocalizations.of(context)
                      .passwordVisibility(hidden: obscureText),
                  onPressed: onToggleVisibility,
                  icon: Icon(
                      obscureText
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      size: 22),
                ),
        ),
      );
}
