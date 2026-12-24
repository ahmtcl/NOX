import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/nox_theme.dart';
import '../../../core/widgets/nox_avatar.dart';
import '../../../core/widgets/nox_ui.dart';
import '../../../core/localization/app_localizations.dart';
import '../../auth/application/auth_controller.dart';
import '../../auth/domain/auth_user.dart';
import '../../discovery/domain/member_avatar.dart';
import '../../discovery/domain/member_sentence.dart';
import '../application/personal_profile_provider.dart';
import '../application/profile_setup_controller.dart';
import '../domain/profile_setup_catalog.dart';
import '../domain/profile_setup_draft.dart';
import '../domain/user_profile.dart';
import 'birth_date_picker.dart';
import 'personal_profile_page.dart';
import 'city_field.dart';
import 'profile_option_chips.dart';

class ProfileEditPage extends ConsumerWidget {
  const ProfileEditPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final value = ref.watch(personalProfileProvider);
    if (auth.status != AuthStatus.authenticated) {
      return const PersonalProfileFrame(
          title: 'Profil Düzenle',
          children: [Text('Profil için giriş yapmalısın.')]);
    }
    return value.when(
        skipLoadingOnRefresh: false,
        skipLoadingOnReload: false,
        loading: () => const PersonalProfileFrame(
            title: 'Profil Düzenle',
            children: [Center(child: CircularProgressIndicator())]),
        error: (_, __) =>
            PersonalProfileFrame(title: 'Profil Düzenle', children: [
              const Text('Profil yüklenemedi.'),
              TextButton(
                  onPressed: () => ref.invalidate(personalProfileProvider),
                  child: const Text('Tekrar dene'))
            ]),
        data: (p) => p == null
            ? const PersonalProfileFrame(
                title: 'Profil Düzenle',
                children: [Text('Henüz profil bilgisi yok.')])
            : _Editor(key: ValueKey(p.uid), profile: p));
  }
}

class _Editor extends ConsumerStatefulWidget {
  const _Editor({super.key, required this.profile});
  final UserProfile profile;
  @override
  ConsumerState<_Editor> createState() => _EditorState();
}

class _EditorState extends ConsumerState<_Editor> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name, _city, _bio, _answer, _sentence;
  late final List<Set<String>> _answers;
  DateTime? _birthDate;
  String? _gender, _avatar;
  bool _saving = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    final p = widget.profile;
    _name = TextEditingController(text: p.displayName ?? '');
    _city = TextEditingController(text: p.city ?? '');
    _bio = TextEditingController(text: p.bio ?? '');
    _answer = TextEditingController(text: p.personalAnswer ?? '');
    _sentence = TextEditingController(text: p.sentence ?? '');
    _gender = p.gender;
    _avatar = p.avatar;
    _answers = profileAnswers(p).map((a) => {...?a}).toList();
  }

  @override
  void dispose() {
    for (final c in [_name, _city, _bio, _answer, _sentence]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    final actor = ref.read(authControllerProvider);
    if (actor.status != AuthStatus.authenticated ||
        actor.user?.id != widget.profile.uid) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    // Merge only supported fields; an existing birth date/age stays intact.
    final data = widget.profile.toFirestore();
    final birthDate = _birthDate;
    data.addAll({
      if (widget.profile.birthDate == null && birthDate != null) ...{
        'birthDate': Timestamp.fromDate(birthDate),
        'age': ageOn(birthDate, DateTime.now().toUtc()),
      },
      if (_gender != null) 'gender': _gender,
      'displayName': _name.text.trim(),
      'city': _city.text.trim(),
      'bio': _bio.text.trim(),
      'sentence': _sentence.text.trim(),
      'avatar': avatarFor(widget.profile.uid, _avatar, _gender),
      if (widget.profile.personalAnswer != null)
        'personalAnswer': _answer.text.trim()
    });
    for (var i = 0; i < _answers.length; i++) {
      data[profileAnswerFields[i]] = _answers[i].toList()..sort();
    }
    try {
      await ref
          .read(profileRepositoryProvider)
          .updateProfile(UserProfile.fromFirestore(data));
      if (!mounted ||
          ref.read(authControllerProvider).user?.id != actor.user!.id) return;
      ref.invalidate(personalProfileProvider);
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Profil kaydedildi.')));
      if (context.canPop()) {
        context.pop();
      } else {
        context.go('/profile');
      }
    } catch (_) {
      if (mounted)
        setState(() => _error = 'Profil kaydedilemedi. Tekrar deneyebilirsin.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return PersonalProfileFrame(title: 'Profil Düzenle', children: [
      Form(
          key: _form,
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(l.avatarLabel, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(l.avatarHelp, style: const TextStyle(color: NoxPalette.muted)),
            const SizedBox(height: 14),
            NoxAvatarPicker(
                uid: widget.profile.uid,
                gender: _gender,
                selected: _avatar,
                label: l.avatarName,
                onSelected:
                    _saving ? null : (id) => setState(() => _avatar = id)),
            const SizedBox(height: 24),
            TextFormField(
                key: const Key('profileSentenceField'),
                controller: _sentence,
                enabled: !_saving,
                minLines: 1,
                maxLines: 4,
                maxLength: maximumSentenceLength,
                textCapitalization: TextCapitalization.sentences,
                validator: (value) =>
                    sentenceHasContact(value ?? '') ? l.sentenceContact : null,
                decoration: InputDecoration(
                    labelText: l.sentenceLabel,
                    helperText: l.sentenceHelp,
                    helperMaxLines: 3,
                    errorMaxLines: 3)),
            const SizedBox(height: 16),
            for (final field in [('Ad', _name), ('Hakkımda', _bio)]) ...[
              TextFormField(
                  controller: field.$2,
                  enabled: !_saving,
                  minLines: 1,
                  maxLines: field.$1 == 'Hakkımda' ? 5 : 1,
                  maxLength:
                      field.$1 == 'Ad' ? maximumNameLength : maximumBioLength,
                  validator: (value) => field.$1 != 'Ad'
                      ? null
                      : (value ?? '').trim().isEmpty
                          ? l.requiredField
                          : sentenceHasContact(value!)
                              ? l.sentenceContact
                              : null,
                  decoration: InputDecoration(
                      labelText: field.$1,
                      helperText:
                          field.$1 == 'Hakkımda' ? l.profileBioHelp : null)),
              const SizedBox(height: 16),
              if (field.$1 == 'Ad') ...[
                CityField(
                    controller: _city,
                    label: 'Şehir',
                    maxLength: maximumCityLength,
                    enabled: !_saving),
                const SizedBox(height: 16)
              ]
            ],
            Text(l.profileGenderLabel,
                style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 8),
            ProfileOptionChips(
                options: profileGenders,
                selected: _gender,
                label: l.profileGender,
                onSelected:
                    _saving ? null : (id) => setState(() => _gender = id)),
            const SizedBox(height: 16),
            // Members who joined before the 18+ check have no birth date and
            // stay out of discovery until they add one. It is write-once.
            if (widget.profile.birthDate == null) ...[
              OutlinedButton.icon(
                  key: const Key('profileBirthDateButton'),
                  onPressed: _saving
                      ? null
                      : () async {
                          final picked =
                              await pickAdultBirthDate(context, _birthDate);
                          if (picked != null && mounted) {
                            setState(() => _birthDate = picked);
                          }
                        },
                  icon: const Icon(Icons.cake_outlined),
                  label: Text(_birthDate == null
                      ? l.profileBirthDatePick
                      : MaterialLocalizations.of(context).formatCompactDate(
                          DateTime(_birthDate!.year, _birthDate!.month,
                              _birthDate!.day)))),
              const SizedBox(height: 6),
              Text(l.profileBirthDateEditHelp),
              const SizedBox(height: 16),
            ],
            for (var i = 0; i < profileQuestions.length; i++) ...[
              NoxCard(
                  child: FormField<Set<String>>(
                      validator: (_) {
                        final q = profileQuestions[i];
                        // Setup permits skipping; answered categories retain the same min/max limits.
                        return _answers[i].isNotEmpty &&
                                (_answers[i].length < q.minimum ||
                                    _answers[i].length > q.maximum)
                            ? l.selectionHint(q.minimum, q.maximum)
                            : null;
                      },
                      builder: (state) => Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                    l.profileQuestion(
                                        profileQuestions[i].question.name),
                                    style:
                                        Theme.of(context).textTheme.titleSmall),
                                const SizedBox(height: 10),
                                Wrap(spacing: 8, runSpacing: 6, children: [
                                  for (final choice
                                      in profileQuestions[i].choices)
                                    FilterChip(
                                        labelStyle: NoxType.style(600,
                                            size: 15,
                                            color:
                                                _answers[i].contains(choice.id)
                                                    ? NoxPalette.ground
                                                    : NoxPalette.text),
                                        label: Text(l.profileOption(choice.id)),
                                        selected:
                                            _answers[i].contains(choice.id),
                                        onSelected: _saving
                                            ? null
                                            : (selected) {
                                                if (selected &&
                                                    _answers[i].length >=
                                                        profileQuestions[i]
                                                            .maximum) return;
                                                setState(() {
                                                  selected
                                                      ? _answers[i]
                                                          .add(choice.id)
                                                      : _answers[i]
                                                          .remove(choice.id);
                                                });
                                                state.didChange(_answers[i]);
                                              }),
                                ]),
                                if (state.hasError)
                                  Text(state.errorText!,
                                      style: TextStyle(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .error)),
                              ]))),
              const SizedBox(height: 14)
            ],
            const SizedBox(height: 10),
            if (widget.profile.personalAnswer != null)
              TextFormField(
                  controller: _answer,
                  enabled: !_saving,
                  maxLength: 180,
                  minLines: 3,
                  maxLines: 6,
                  validator: (v) =>
                      (v?.length ?? 0) > 180 ? 'En fazla 180 karakter.' : null,
                  decoration: InputDecoration(labelText: l.privateAnswerLabel)),
            if (_error != null)
              Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(_error!,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error))),
            FilledButton(
                onPressed: _saving ? null : _save,
                child: Text(_saving ? 'Kaydediliyor…' : 'Kaydet')),
          ]))
    ]);
  }
}
