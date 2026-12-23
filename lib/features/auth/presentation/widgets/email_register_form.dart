import 'package:flutter/material.dart';

import '../../../../core/localization/app_localizations.dart';
import '../auth_validators.dart';
import 'auth_scaffold.dart';
import 'auth_submit_button.dart';

class EmailRegisterForm extends StatefulWidget {
  const EmailRegisterForm(
      {super.key, required this.loading, required this.onSubmit});
  final bool loading;
  final void Function(String email, String password) onSubmit;
  @override
  State<EmailRegisterForm> createState() => _EmailRegisterFormState();
}

class _EmailRegisterFormState extends State<EmailRegisterForm> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _obscure = true;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  void _toggle() => setState(() => _obscure = !_obscure);

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Form(
        key: _form,
        child: Column(children: [
          AuthTextField(
              warm: true,
              controller: _email,
              label: l.email,
              autofillHints: const [AutofillHints.email],
              validator: (v) => emailValue(v, l)),
          const SizedBox(height: 14),
          AuthTextField(
              warm: true,
              controller: _password,
              label: l.password,
              autofillHints: const [AutofillHints.newPassword],
              obscureText: _obscure,
              onToggleVisibility: _toggle,
              validator: (v) => strongPassword(v, l)),
          const SizedBox(height: 14),
          AuthTextField(
              warm: true,
              controller: _confirm,
              label: l.confirmPassword,
              autofillHints: const [AutofillHints.newPassword],
              obscureText: _obscure,
              onToggleVisibility: _toggle,
              validator: (v) =>
                  v == _password.text ? null : l.passwordsDoNotMatch),
          const SizedBox(height: 12),
          Text(l.passwordRequirements,
              style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 8),
          Text(l.ageRequirement, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 20),
          AuthSubmitButton(
              label: l.register,
              loading: widget.loading,
              onPressed: () {
                if (_form.currentState!.validate()) {
                  widget.onSubmit(_email.text, _password.text);
                }
              }),
        ]));
  }
}
