import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/nox_ui.dart';
import '../../../core/localization/app_localizations.dart';
import '../../auth/application/auth_controller.dart';
import '../../auth/domain/auth_user.dart';
import '../../discovery/application/discovery_controller.dart';
import '../application/profile_setup_controller.dart';
import '../domain/profile_setup_draft.dart';
import '../domain/user_profile.dart';
import 'personal_profile_page.dart';
import 'profile_option_chips.dart';

/// 80 is the open upper end; keep in sync with `wants` in functions/reveal.js.
const _minAge = 18, _maxAge = 80;

final discoveryPreferencesProvider =
    FutureProvider.autoDispose<UserPreferences?>((ref) async {
  final auth = ref.watch(authControllerProvider);
  if (auth.status != AuthStatus.authenticated) return null;
  return ref.watch(profileRepositoryProvider).getPreferences(auth.user!.id);
});

class DiscoveryPreferencesPage extends ConsumerWidget {
  const DiscoveryPreferencesPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(discoveryPreferencesProvider);
    return PersonalProfileFrame(
        title: 'Keşif Tercihleri',
        children: value.when(
            loading: () => [const Center(child: CircularProgressIndicator())],
            error: (_, __) => [
                  const Text('Tercihler yüklenemedi.'),
                  TextButton(
                      onPressed: () =>
                          ref.invalidate(discoveryPreferencesProvider),
                      child: const Text('Tekrar dene'))
                ],
            data: (preferences) => [_Form(preferences: preferences)]));
  }
}

class _Form extends ConsumerStatefulWidget {
  const _Form({required this.preferences});
  final UserPreferences? preferences;
  @override
  ConsumerState<_Form> createState() => _FormState();
}

class _FormState extends ConsumerState<_Form> {
  late String _gender = widget.preferences?.preferredGender ?? 'everyone';
  late bool _visible = widget.preferences?.discoveryEnabled ?? true;
  late RangeValues _age = _initialAge();
  bool _saving = false;

  RangeValues _initialAge() {
    final range = widget.preferences?.preferredAgeRange;
    if (range == null || range.length != 2 || range[0] > range[1]) {
      return RangeValues(_minAge.toDouble(), _maxAge.toDouble());
    }
    double fit(int age) => age.clamp(_minAge, _maxAge).toDouble();
    return RangeValues(fit(range[0]), fit(range[1]));
  }

  Future<void> _save() async {
    final uid = ref.read(authControllerProvider).user?.id;
    if (_saving || uid == null) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);
    try {
      await ref.read(profileRepositoryProvider).updatePreferences(
          UserPreferences(
              uid: uid,
              preferredGender: _gender,
              preferredAgeRange: [_age.start.round(), _age.end.round()],
              discoveryEnabled: _visible));
      ref.invalidate(discoveryPreferencesProvider);
      ref.invalidate(discoveryControllerProvider);
      messenger.showSnackBar(
          const SnackBar(content: Text('Tercihlerin kaydedildi.')));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(
          content: Text(
              'Tercihlerin kaydedilemedi. Profilinde doğum tarihin yoksa önce onu ekle, sonra tekrar dene.')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final end = _age.end.round();
    final title = Theme.of(context).textTheme.titleSmall;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      NoxCard(
          margin: const EdgeInsets.only(bottom: 12),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(l.profilePreferenceLabel, style: title),
            const SizedBox(height: 10),
            ProfileOptionChips(
                options: genderPreferences,
                selected: _gender,
                label: l.genderPreference,
                onSelected: _saving
                    ? null
                    : (value) => setState(() => _gender = value)),
          ])),
      NoxCard(
          margin: const EdgeInsets.only(bottom: 12),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(
                'Yaş aralığı: ${_age.start.round()} – $end'
                '${end == _maxAge ? '+' : ''}',
                style: title),
            RangeSlider(
                min: _minAge.toDouble(),
                max: _maxAge.toDouble(),
                divisions: _maxAge - _minAge,
                values: _age,
                onChanged:
                    _saving ? null : (value) => setState(() => _age = value)),
          ])),
      NoxCard(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: SwitchListTile(
              title: const Text('Keşfet’te görün'),
              subtitle: const Text(
                  'Kapatınca yeni kişiler seni görmez. Eşleşmelerin ve sohbetlerin sürer.'),
              value: _visible,
              onChanged: _saving
                  ? null
                  : (value) => setState(() => _visible = value))),
      const SizedBox(height: 24),
      FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Kaydediliyor…' : 'Kaydet')),
    ]);
  }
}
