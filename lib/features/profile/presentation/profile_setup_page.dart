import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../features/auth/application/auth_controller.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/theme/nox_theme.dart';
import '../../../core/widgets/nox_avatar.dart';
import '../../../core/widgets/nox_talk.dart';
import '../../../core/widgets/nox_ui.dart';
import '../../discovery/domain/member_sentence.dart';
import '../../onboarding/presentation/widgets/opening_theme.dart';
import '../application/profile_setup_controller.dart';
import '../domain/profile_setup_catalog.dart';
import '../domain/profile_setup_draft.dart';
import 'birth_date_picker.dart';
import 'city_field.dart';
import 'profile_option_chips.dart';

class ProfileSetupPage extends ConsumerStatefulWidget {
  const ProfileSetupPage({super.key});

  @override
  ConsumerState<ProfileSetupPage> createState() => _ProfileSetupPageState();
}

const _identityStep = 10, _personalStep = 11, _summaryStep = 12;

class _ProfileSetupPageState extends ConsumerState<ProfileSetupPage> {
  final _answerController = TextEditingController();
  final _nameController = TextEditingController();
  final _cityController = TextEditingController();
  final _bioController = TextEditingController();
  var _step = 0;
  var _didSeedAnswer = false;

  @override
  void dispose() {
    _answerController.dispose();
    _nameController.dispose();
    _cityController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  void _moveTo(int target) {
    setState(() => _step = target.clamp(0, _summaryStep));
  }

  void _select(ProfileQuestionDefinition definition, String choiceId) {
    final selected = ref
            .read(profileSetupControllerProvider)
            .valueOrNull
            ?.choicesFor(definition.question) ??
        const <String>{};
    if (!selected.contains(choiceId) && selected.length >= definition.maximum) {
      return;
    }
    if (!MediaQuery.of(context).disableAnimations)
      HapticFeedback.selectionClick();
    ref.read(profileSetupControllerProvider.notifier).toggleChoice(
          definition.question,
          choiceId,
          maximum: definition.maximum,
        );
  }

  @override
  Widget build(BuildContext context) {
    final draft = ref.watch(profileSetupControllerProvider).valueOrNull;
    final l10n = AppLocalizations.of(context);
    if (draft == null) {
      return const OpeningTheme(
          child: Scaffold(body: Center(child: CircularProgressIndicator())));
    }
    if (!_didSeedAnswer) {
      _answerController.text = draft.sentence;
      _nameController.text = draft.displayName;
      _cityController.text = draft.city;
      _bioController.text = draft.bio;
      _didSeedAnswer = true;
    }
    const totalSteps = _summaryStep;
    final progressStep = _step.clamp(0, totalSteps);
    return OpeningTheme(
        child: Scaffold(
      body: NoxBackdrop(
          child: Center(
              child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: LayoutBuilder(builder: (context, box) {
                    final actions = _Actions(
                      step: _step,
                      draft: draft,
                      saveState: ref.watch(profileSetupSaveControllerProvider),
                      onBack: _step == 0 ? null : () => _moveTo(_step - 1),
                      onSkip:
                          _step < totalSteps ? () => _moveTo(_step + 1) : null,
                      onNext: () => _next(draft),
                    );
                    // Short screens and open keyboards need the whole height.
                    final pinned = box.maxHeight > 520 &&
                        MediaQuery.textScalerOf(context).scale(14) < 20;
                    return Column(children: [
                      Expanded(
                          child: AnimatedSwitcher(
                        duration: MediaQuery.of(context).disableAnimations
                            ? Duration.zero
                            : const Duration(milliseconds: 220),
                        // A new scroll view per step starts every step on top.
                        child: SingleChildScrollView(
                            key: ValueKey(_step),
                            padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _ProgressHeader(
                                    step: progressStep, total: totalSteps),
                                const SizedBox(height: 28),
                                _content(context, l10n, draft),
                                if (!pinned) ...[
                                  const SizedBox(height: 16),
                                  actions,
                                ],
                              ],
                            )),
                      )),
                      if (pinned)
                        Padding(
                            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                            child: actions),
                    ]);
                  })))),
    ));
  }

  Widget _content(
      BuildContext context, AppLocalizations l10n, ProfileSetupDraft draft) {
    if (_step < profileQuestions.length) {
      final definition = profileQuestions[_step];
      return _QuestionStep(
        definition: definition,
        selected: draft.choicesFor(definition.question),
        onSelect: (id) => _select(definition, id),
      );
    }
    if (_step == _identityStep) {
      final controller = ref.read(profileSetupControllerProvider.notifier);
      return _IdentityStep(
        draft: draft,
        name: _nameController,
        city: _cityController,
        bio: _bioController,
        onBioChanged: (value) => controller.setIdentity(bio: value),
        onNameChanged: (value) => controller.setIdentity(displayName: value),
        onCityChanged: (value) => controller.setIdentity(city: value),
        onGender: (value) => controller.setIdentity(gender: value),
        onPreference: (value) => controller.setIdentity(preferredGender: value),
        onPickBirthDate: () => _pickBirthDate(draft.birthDate),
      );
    }
    if (_step == _personalStep) {
      return _PersonalStep(
        controller: _answerController,
        limit: maximumSentenceLength,
        uid: ref.watch(authControllerProvider).user?.id ?? '',
        avatar: draft.avatar,
        gender: draft.gender,
        photo: draft.photoInDiscovery,
        onPhoto: (show) => ref
            .read(profileSetupControllerProvider.notifier)
            .setPhotoInDiscovery(show),
        onAvatar: (id) =>
            ref.read(profileSetupControllerProvider.notifier).setAvatar(id),
        onChanged: (value) => ref
            .read(profileSetupControllerProvider.notifier)
            .setSentence(value),
      );
    }
    return _SummaryStep(draft: draft);
  }

  Future<void> _pickBirthDate(DateTime? current) async {
    final picked = await pickAdultBirthDate(context, current);
    if (picked == null || !mounted) return;
    await ref
        .read(profileSetupControllerProvider.notifier)
        .setBirthDate(picked);
  }

  Future<void> _next(ProfileSetupDraft draft) async {
    if (_step < profileQuestions.length) {
      final definition = profileQuestions[_step];
      if (draft.choicesFor(definition.question).length < definition.minimum)
        return;
      _moveTo(_step + 1);
      return;
    }
    if (_step < _summaryStep) {
      if (draft.hasIdentity &&
          (_step != _personalStep ||
              (draft.photoInDiscovery != null &&
                  !sentenceHasContact(draft.sentence)))) {
        _moveTo(_step + 1);
      }
      return;
    }
    if (!draft.hasIdentity) {
      _moveTo(_identityStep);
      return;
    }
    final didSave = await ref
        .read(profileSetupSaveControllerProvider.notifier)
        .complete(ref.read(authControllerProvider).user);
    if (!mounted) return;
    if (didSave) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context).profileCompleted)),
      );
      context.go('/home');
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(AppLocalizations.of(context).profileSaveFailed)),
    );
  }
}

class _ProgressHeader extends StatelessWidget {
  const _ProgressHeader({required this.step, required this.total});
  final int step;
  final int total;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          NoxSteps(done: step == total ? total : step + 1, total: total),
          const SizedBox(height: 10),
          Text(
            '${step == total ? total : step + 1} / $total',
            semanticsLabel:
                '${step == total ? total : step + 1} / $total. adım',
            style: const TextStyle(color: NoxPalette.muted, fontSize: 13),
          ),
        ],
      );
}

class _QuestionStep extends StatelessWidget {
  const _QuestionStep(
      {required this.definition,
      required this.selected,
      required this.onSelect});
  final ProfileQuestionDefinition definition;
  final Set<String> selected;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SingleChildScrollView(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(l10n.profileQuestion(definition.question.name),
            style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 8),
        Text(l10n.selectionHint(definition.minimum, definition.maximum),
            style: Theme.of(context)
                .textTheme
                .bodyMedium
                ?.copyWith(color: NoxPalette.muted)),
        const SizedBox(height: 6),
        Text(l10n.selectedCount(selected.length, definition.maximum),
            style: Theme.of(context)
                .textTheme
                .labelMedium
                ?.copyWith(color: NoxPalette.muted)),
        const SizedBox(height: 20),
        Wrap(spacing: 10, runSpacing: 10, children: [
          for (final choice in definition.choices)
            _ChoiceCard(
                choice: choice,
                label: l10n.profileOption(choice.id),
                selected: selected.contains(choice.id),
                onTap: () => onSelect(choice.id)),
        ]),
      ]),
    );
  }
}

class _ChoiceCard extends StatelessWidget {
  const _ChoiceCard(
      {required this.choice,
      required this.label,
      required this.selected,
      required this.onTap});
  final ProfileChoice choice;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: selected,
        label: label,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            customBorder: const StadiumBorder(),
            child: AnimatedContainer(
              duration: MediaQuery.of(context).disableAnimations
                  ? Duration.zero
                  : const Duration(milliseconds: 160),
              constraints: const BoxConstraints(minHeight: 48),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: ShapeDecoration(
                  color: selected ? NoxPalette.lilac : NoxPalette.raised,
                  shape: const StadiumBorder()),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(choice.emoji, style: const TextStyle(fontSize: 18)),
                const SizedBox(width: 8),
                Flexible(
                    child: Text(label,
                        style: NoxType.style(600,
                            size: 16,
                            color: selected
                                ? NoxPalette.ground
                                : NoxPalette.text))),
                if (selected) ...[
                  const SizedBox(width: 6),
                  const Icon(Icons.check_circle,
                      size: 18, color: NoxPalette.ground),
                ],
              ]),
            ),
          ),
        ),
      );
}

class _IdentityStep extends StatelessWidget {
  const _IdentityStep(
      {required this.draft,
      required this.name,
      required this.city,
      required this.bio,
      required this.onBioChanged,
      required this.onNameChanged,
      required this.onCityChanged,
      required this.onGender,
      required this.onPreference,
      required this.onPickBirthDate});
  final ProfileSetupDraft draft;
  final TextEditingController name, city, bio;
  final ValueChanged<String> onBioChanged;
  final ValueChanged<String> onNameChanged, onCityChanged, onGender;
  final ValueChanged<String> onPreference;
  final VoidCallback onPickBirthDate;
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final birthDate = draft.birthDate;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(l10n.profileIdentityTitle,
          style: Theme.of(context).textTheme.headlineMedium),
      const SizedBox(height: 8),
      Text(l10n.profileIdentityBody,
          style: Theme.of(context)
              .textTheme
              .bodyMedium
              ?.copyWith(color: NoxPalette.muted)),
      const SizedBox(height: 24),
      TextField(
          key: const Key('profileNameField'),
          controller: name,
          maxLength: maximumNameLength,
          textCapitalization: TextCapitalization.words,
          autofillHints: const [AutofillHints.givenName],
          onChanged: onNameChanged,
          decoration: InputDecoration(
              labelText: l10n.profileNameLabel,
              errorMaxLines: 3,
              errorText:
                  sentenceHasContact(name.text) ? l10n.sentenceContact : null)),
      const SizedBox(height: 12),
      Text(l10n.profileBirthDateLabel,
          style: Theme.of(context).textTheme.titleSmall),
      const SizedBox(height: 8),
      OutlinedButton.icon(
          key: const Key('profileBirthDateButton'),
          onPressed: onPickBirthDate,
          icon: const Icon(Icons.cake_outlined),
          label: Text(birthDate == null
              ? l10n.profileBirthDatePick
              : MaterialLocalizations.of(context).formatCompactDate(
                  DateTime(birthDate.year, birthDate.month, birthDate.day)))),
      const SizedBox(height: 6),
      Text(l10n.profileBirthDateHelp,
          style: Theme.of(context)
              .textTheme
              .labelMedium
              ?.copyWith(color: NoxPalette.muted)),
      const SizedBox(height: 20),
      Text(l10n.profileGenderLabel,
          style: Theme.of(context).textTheme.titleSmall),
      const SizedBox(height: 8),
      ProfileOptionChips(
          options: profileGenders,
          selected: draft.gender,
          label: l10n.profileGender,
          onSelected: onGender),
      const SizedBox(height: 20),
      Text(l10n.profilePreferenceLabel,
          style: Theme.of(context).textTheme.titleSmall),
      const SizedBox(height: 8),
      ProfileOptionChips(
          options: genderPreferences,
          selected: draft.preferredGender,
          label: l10n.genderPreference,
          onSelected: onPreference),
      const SizedBox(height: 20),
      CityField(
          controller: city,
          label: l10n.profileCityLabel,
          maxLength: maximumCityLength,
          onChanged: onCityChanged),
      const SizedBox(height: 12),
      TextField(
          key: const Key('profileBioField'),
          controller: bio,
          maxLength: maximumBioLength,
          minLines: 3,
          maxLines: 6,
          textCapitalization: TextCapitalization.sentences,
          onChanged: onBioChanged,
          decoration: InputDecoration(
              labelText: l10n.profileBioLabel,
              helperText: l10n.profileBioHelp,
              helperMaxLines: 2)),
    ]);
  }
}

class _PersonalStep extends StatelessWidget {
  const _PersonalStep(
      {required this.controller,
      required this.limit,
      required this.uid,
      required this.avatar,
      required this.gender,
      required this.photo,
      required this.onPhoto,
      required this.onAvatar,
      required this.onChanged});
  final String uid;
  final String? avatar, gender;
  final bool? photo;
  final ValueChanged<bool> onPhoto;
  final ValueChanged<String> onAvatar;
  final TextEditingController controller;
  final int limit;
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(l10n.profilePersonalTitle,
          style: Theme.of(context).textTheme.headlineMedium),
      const SizedBox(height: 8),
      Text(l10n.profilePersonalBody,
          style: Theme.of(context)
              .textTheme
              .bodyMedium
              ?.copyWith(color: NoxPalette.muted)),
      const SizedBox(height: 24),
      TextField(
          controller: controller,
          maxLength: limit,
          minLines: 3,
          maxLines: 5,
          style: noxVoice(controller.text, NoxPalette.text),
          onChanged: onChanged,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
              hintText: l10n.profilePersonalHint,
              hintStyle: const TextStyle(
                  fontSize: 17, color: NoxPalette.muted, height: 1.3),
              hintMaxLines: 3,
              errorText: sentenceHasContact(controller.text)
                  ? l10n.sentenceContact
                  : null,
              errorMaxLines: 3,
              counterText: '')),
      const SizedBox(height: 8),
      Text(l10n.charactersRemaining(limit - controller.text.length),
          style: Theme.of(context)
              .textTheme
              .labelMedium
              ?.copyWith(color: NoxPalette.muted)),
      const SizedBox(height: 24),
      Text(l10n.avatarLabel, style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 4),
      Text(l10n.avatarHelp, style: const TextStyle(color: NoxPalette.muted)),
      const SizedBox(height: 14),
      NoxAvatarPicker(
          uid: uid,
          gender: gender,
          selected: avatar,
          label: l10n.avatarName,
          onSelected: onAvatar),
      const SizedBox(height: 28),
      Text(l10n.photoChoiceTitle,
          style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 4),
      Text(l10n.photoChoiceBody,
          style: const TextStyle(color: NoxPalette.muted)),
      const SizedBox(height: 14),
      ProfileOptionChips(
          options: const ['show', 'hide'],
          selected: switch (photo) {
            true => 'show',
            false => 'hide',
            null => null
          },
          label: l10n.photoChoice,
          onSelected: (choice) => onPhoto(choice == 'show')),
    ]));
  }
}

class _SummaryStep extends StatelessWidget {
  const _SummaryStep({required this.draft});
  final ProfileSetupDraft draft;
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final entries =
        draft.selections.entries.where((entry) => entry.value.isNotEmpty);
    return SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(l10n.profileSummaryTitle,
          style: Theme.of(context).textTheme.headlineMedium),
      const SizedBox(height: 8),
      Text(l10n.profileSummaryBody,
          style: Theme.of(context)
              .textTheme
              .bodyMedium
              ?.copyWith(color: NoxPalette.muted)),
      const SizedBox(height: 24),
      ...entries.map((entry) => Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: _SummaryGroup(
              title: l10n.profileQuestion(entry.key.name),
              values: entry.value.map(l10n.profileOption).toList()))),
      if (draft.sentence.trim().isNotEmpty)
        _SummaryGroup(
            title: l10n.sentenceLabel, values: [draft.sentence.trim()]),
    ]));
  }
}

class _SummaryGroup extends StatelessWidget {
  const _SummaryGroup({required this.title, required this.values});
  final String title;
  final List<String> values;
  @override
  Widget build(BuildContext context) => NoxCard(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(title, style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        Text(values.join(' · '),
            style: Theme.of(context)
                .textTheme
                .bodyMedium
                ?.copyWith(color: NoxPalette.muted))
      ]));
}

class _Actions extends StatelessWidget {
  const _Actions(
      {required this.step,
      required this.draft,
      required this.saveState,
      required this.onBack,
      required this.onSkip,
      required this.onNext});
  final int step;
  final ProfileSetupDraft draft;
  final ProfileSetupSaveState saveState;
  final VoidCallback? onBack;
  final VoidCallback? onSkip;
  final VoidCallback onNext;
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isSummary = step == _summaryStep;
    final definition =
        step < profileQuestions.length ? profileQuestions[step] : null;
    final canContinue = definition == null
        ? draft.hasIdentity &&
            (step < _personalStep || !sentenceHasContact(draft.sentence)) &&
            (step != _personalStep || draft.photoInDiscovery != null)
        : draft.choicesFor(definition.question).length >= definition.minimum;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      FilledButton(
          onPressed: canContinue && !saveState.isSaving ? onNext : null,
          child: saveState.isSaving && isSummary
              ? Row(mainAxisSize: MainAxisSize.min, children: [
                  const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2)),
                  const SizedBox(width: 8),
                  Flexible(child: Text(l10n.profileSaving))
                ])
              : Text(isSummary ? l10n.profileFinish : l10n.profileContinue)),
      if (onBack != null || step < profileQuestions.length)
        Wrap(alignment: WrapAlignment.spaceBetween, children: [
          if (onBack != null)
            TextButton(onPressed: onBack, child: Text(l10n.profileBack)),
          if (step < profileQuestions.length && onSkip != null)
            TextButton(onPressed: onSkip, child: Text(l10n.profileSkip)),
        ]),
    ]);
  }
}
