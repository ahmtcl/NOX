import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../features/auth/application/auth_controller.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/theme/nox_theme.dart';
import '../../splash/presentation/welcome_page.dart';
import '../../onboarding/presentation/widgets/opening_theme.dart';
import '../application/profile_setup_controller.dart';
import '../domain/profile_setup_catalog.dart';
import '../domain/profile_setup_draft.dart';

class ProfileSetupPage extends ConsumerStatefulWidget {
  const ProfileSetupPage({super.key});

  @override
  ConsumerState<ProfileSetupPage> createState() => _ProfileSetupPageState();
}

class _ProfileSetupPageState extends ConsumerState<ProfileSetupPage> {
  static const _personalAnswerLimit = 180;
  final _answerController = TextEditingController();
  var _step = 0;
  var _didSeedAnswer = false;

  @override
  void dispose() {
    _answerController.dispose();
    super.dispose();
  }

  void _moveTo(int target) {
    setState(() => _step = target.clamp(0, profileQuestions.length + 1));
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
      _answerController.text = draft.personalAnswer;
      _didSeedAnswer = true;
    }
    final totalSteps = profileQuestions.length + 1;
    final progressStep = _step.clamp(0, totalSteps);
    return OpeningTheme(
        child: Scaffold(
      body: Stack(children: [
        const Positioned.fill(child: WelcomeBackground()),
        SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: SingleChildScrollView(
                  child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _ProgressHeader(step: progressStep, total: totalSteps),
                    const SizedBox(height: 24),
                    AnimatedSwitcher(
                      duration: MediaQuery.of(context).disableAnimations
                          ? Duration.zero
                          : const Duration(milliseconds: 220),
                      child: KeyedSubtree(
                        key: ValueKey(_step),
                        child: _content(context, l10n, draft),
                      ),
                    ),
                    const SizedBox(height: 16),
                    _Actions(
                      step: _step,
                      draft: draft,
                      saveState: ref.watch(profileSetupSaveControllerProvider),
                      onBack: _step == 0 ? null : () => _moveTo(_step - 1),
                      onSkip:
                          _step < totalSteps ? () => _moveTo(_step + 1) : null,
                      onNext: () => _next(draft),
                    ),
                  ],
                ),
              )),
            ),
          ),
        ),
      ]),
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
    if (_step == profileQuestions.length) {
      return _PersonalStep(
        controller: _answerController,
        limit: _personalAnswerLimit,
        birthDate: draft.birthDate,
        onPickBirthDate: () => _pickBirthDate(draft.birthDate),
        onChanged: (value) => ref
            .read(profileSetupControllerProvider.notifier)
            .setPersonalAnswer(value),
      );
    }
    return _SummaryStep(draft: draft);
  }

  Future<void> _pickBirthDate(DateTime? current) async {
    final now = DateTime.now();
    final latest = DateTime(now.year - minimumUserAge, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: current == null
          ? latest
          : DateTime(current.year, current.month, current.day),
      firstDate: DateTime(now.year - 100),
      lastDate: latest,
      initialDatePickerMode: DatePickerMode.year,
      helpText: AppLocalizations.of(context).profileBirthDatePick,
    );
    if (picked == null || !mounted) return;
    await ref.read(profileSetupControllerProvider.notifier).setBirthDate(picked);
  }

  Future<void> _next(ProfileSetupDraft draft) async {
    if (_step < profileQuestions.length) {
      final definition = profileQuestions[_step];
      if (draft.choicesFor(definition.question).length < definition.minimum)
        return;
      _moveTo(_step + 1);
      return;
    }
    if (_step == profileQuestions.length) {
      if (!isAdultBirthDate(draft.birthDate)) return;
      _moveTo(_step + 1);
      return;
    }
    if (!isAdultBirthDate(draft.birthDate)) {
      _moveTo(profileQuestions.length);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context).profileUnderage)),
      );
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
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            SizedBox(
                height: 48,
                width: 64,
                child: Image.asset('assets/branding/nox_brand_overlay.png',
                    fit: BoxFit.contain)),
            const Spacer(),
            Text(
              '${step == total ? total : step + 1} / $total',
              semanticsLabel:
                  'Progress ${step == total ? total : step + 1} of $total',
            ),
          ]),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: step == total ? 1 : (step + 1) / total,
              minHeight: 6,
            ),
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
        Text(l10n.profileDiscoveryEyebrow,
            style: Theme.of(context)
                .textTheme
                .labelLarge
                ?.copyWith(color: WelcomePage.navy, letterSpacing: 1.4)),
        const SizedBox(height: 10),
        Text(l10n.profileQuestion(definition.question.name),
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontFamily: NoxTypography.editorial,
                fontWeight: FontWeight.w400)),
        const SizedBox(height: 8),
        Text(l10n.selectionHint(definition.minimum, definition.maximum),
            style: Theme.of(context)
                .textTheme
                .bodyMedium
                ?.copyWith(color: WelcomePage.navy)),
        const SizedBox(height: 6),
        Text(l10n.selectedCount(selected.length, definition.maximum),
            style: Theme.of(context)
                .textTheme
                .labelMedium
                ?.copyWith(color: WelcomePage.navy)),
        const SizedBox(height: 20),
        for (final choice in definition.choices)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _ChoiceCard(
                choice: choice,
                label: l10n.profileOption(choice.id),
                selected: selected.contains(choice.id),
                onTap: () => onSelect(choice.id)),
          ),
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
            borderRadius: BorderRadius.circular(18),
            child: AnimatedContainer(
              duration: MediaQuery.of(context).disableAnimations
                  ? Duration.zero
                  : const Duration(milliseconds: 160),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
              decoration: BoxDecoration(
                color: selected
                    ? const Color(0xFFEDE9F1)
                    : WelcomePage.cream.withValues(alpha: .9),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                    color: selected
                        ? WelcomePage.navy
                        : WelcomePage.navy.withValues(alpha: .16),
                    width: selected ? 1.5 : 1),
              ),
              child: Row(children: [
                Text(choice.emoji, style: const TextStyle(fontSize: 22)),
                const SizedBox(width: 10),
                Expanded(child: Text(label)),
                if (selected)
                  const Icon(Icons.check_circle, color: WelcomePage.navy),
              ]),
            ),
          ),
        ),
      );
}

class _PersonalStep extends StatelessWidget {
  const _PersonalStep(
      {required this.controller,
      required this.limit,
      required this.onChanged,
      required this.birthDate,
      required this.onPickBirthDate});
  final TextEditingController controller;
  final int limit;
  final ValueChanged<String> onChanged;
  final DateTime? birthDate;
  final VoidCallback onPickBirthDate;
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(l10n.profileDiscoveryEyebrow,
          style: Theme.of(context)
              .textTheme
              .labelLarge
              ?.copyWith(color: WelcomePage.navy, letterSpacing: 1.4)),
      const SizedBox(height: 10),
      Text(l10n.profilePersonalTitle,
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              fontFamily: NoxTypography.editorial,
              fontWeight: FontWeight.w400)),
      const SizedBox(height: 8),
      Text(l10n.profilePersonalBody,
          style: Theme.of(context)
              .textTheme
              .bodyMedium
              ?.copyWith(color: WelcomePage.navy)),
      const SizedBox(height: 24),
      Text(l10n.profileBirthDateLabel,
          style: Theme.of(context).textTheme.titleSmall),
      const SizedBox(height: 8),
      OutlinedButton.icon(
          key: const Key('profileBirthDateButton'),
          onPressed: onPickBirthDate,
          icon: const Icon(Icons.cake_outlined),
          label: Text(birthDate == null
              ? l10n.profileBirthDatePick
              : MaterialLocalizations.of(context).formatMediumDate(
                  DateTime(birthDate!.year, birthDate!.month, birthDate!.day)))),
      const SizedBox(height: 6),
      Text(l10n.profileBirthDateHelp,
          style: Theme.of(context)
              .textTheme
              .labelMedium
              ?.copyWith(color: WelcomePage.navy)),
      const SizedBox(height: 20),
      TextField(
          controller: controller,
          maxLength: limit,
          minLines: 5,
          maxLines: 7,
          onChanged: onChanged,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
              hintText: l10n.profilePersonalHint,
              alignLabelWithHint: true,
              filled: true,
              fillColor: WelcomePage.cream.withValues(alpha: .9),
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(20)))),
      Text(l10n.charactersRemaining(limit - controller.text.length),
          style: Theme.of(context)
              .textTheme
              .labelMedium
              ?.copyWith(color: WelcomePage.navy)),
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
      Text(l10n.profileSummaryEyebrow,
          style: Theme.of(context)
              .textTheme
              .labelLarge
              ?.copyWith(color: WelcomePage.navy, letterSpacing: 1.4)),
      const SizedBox(height: 10),
      Text(l10n.profileSummaryTitle,
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              fontFamily: NoxTypography.editorial,
              fontWeight: FontWeight.w400)),
      const SizedBox(height: 8),
      Text(l10n.profileSummaryBody,
          style: Theme.of(context)
              .textTheme
              .bodyMedium
              ?.copyWith(color: WelcomePage.navy)),
      const SizedBox(height: 24),
      ...entries.map((entry) => Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: _SummaryGroup(
              title: l10n.profileQuestion(entry.key.name),
              values: entry.value.map(l10n.profileOption).toList()))),
      if (draft.personalAnswer.trim().isNotEmpty)
        _SummaryGroup(
            title: l10n.profilePersonalTitle,
            values: [draft.personalAnswer.trim()]),
    ]));
  }
}

class _SummaryGroup extends StatelessWidget {
  const _SummaryGroup({required this.title, required this.values});
  final String title;
  final List<String> values;
  @override
  Widget build(BuildContext context) => Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
          color: WelcomePage.cream.withValues(alpha: .9),
          borderRadius: BorderRadius.circular(18)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        Text(values.join(' · '),
            style: Theme.of(context)
                .textTheme
                .bodyMedium
                ?.copyWith(color: WelcomePage.navy))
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
    final isSummary = step > profileQuestions.length;
    final definition =
        step < profileQuestions.length ? profileQuestions[step] : null;
    final needsBirthDate = step >= profileQuestions.length;
    final canContinue = needsBirthDate
        ? isAdultBirthDate(draft.birthDate)
        : definition == null ||
            draft.choicesFor(definition.question).length >= definition.minimum;
    return Wrap(
        alignment: WrapAlignment.end,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 8,
        children: [
          if (onBack != null)
            TextButton(onPressed: onBack, child: Text(l10n.profileBack)),
          if (step < profileQuestions.length && onSkip != null)
            TextButton(onPressed: onSkip, child: Text(l10n.profileSkip)),
          const SizedBox(width: 8),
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
                  : Text(
                      isSummary ? l10n.profileFinish : l10n.profileContinue)),
        ]);
  }
}
