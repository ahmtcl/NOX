import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/nox_theme.dart';
import '../../../core/widgets/nox_emblem.dart';
import '../../../core/widgets/nox_talk.dart';
import '../../../core/widgets/nox_ui.dart';
import '../../auth/application/auth_controller.dart';
import '../../onboarding/presentation/widgets/opening_theme.dart';
import '../application/three_questions_controller.dart';
import '../application/discovery_room_controller.dart';
import '../../safety/presentation/member_safety_actions.dart';
import '../domain/discovery_answer.dart';
import '../domain/discovery_question_pool.dart';

class ThreeQuestionsPage extends ConsumerWidget {
  const ThreeQuestionsPage(
      {super.key,
      required this.sessionId,
      required this.userAUid,
      required this.userBUid});
  final String sessionId, userAUid, userBUid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = (
      sessionId: sessionId,
      userAUid: userAUid,
      userBUid: userBUid,
      userUid: ref.watch(authControllerProvider).user?.id ?? ''
    );
    final state = ref.watch(threeQuestionsProvider(key));
    return OpeningTheme(
        child: Scaffold(
      appBar: AppBar(leading: const NoxBack(), actions: [
        MemberSafetyActions(
            otherUid: key.userUid == userAUid ? userBUid : userAUid,
            canEndMatch: true)
      ]),
      body: NoxBackdrop(
          child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              child: Center(
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        NoxTitle('Üç Soru'),
                        const SizedBox(height: 8),
                        const Text(
                            'İkiniz de yanıtlayınca cevaplar aynı anda açılır.',
                            style: TextStyle(
                                color: NoxPalette.muted,
                                fontSize: 16,
                                height: 1.4)),
                        const SizedBox(height: 20),
                        state.when(
                          loading: () =>
                              const Center(child: CircularProgressIndicator()),
                          error: (_, __) => _Status(
                              text: 'Sorular yüklenemedi.',
                              onRetry: () => ref
                                  .read(threeQuestionsProvider(key).notifier)
                                  .refresh()),
                          data: (value) {
                            if (value.phase == QuestionsPhase.complete) {
                              return NoxStatus(
                                  icon: Icons.mark_chat_read_outlined,
                                  title: 'Üç soru tamamlandı.',
                                  body: 'Şimdi sıra konuşmakta.',
                                  actionLabel: 'Gizli Sohbete Geç',
                                  primary: true,
                                  onAction: () => context.pushReplacement(
                                      discoverySessionLocation(
                                          value.session!)));
                            }
                            if (value.phase != QuestionsPhase.ready) {
                              return _Status(
                                  text: switch (value.phase) {
                                    QuestionsPhase.empty =>
                                      'Oturum bulunamadı.',
                                    QuestionsPhase.forbidden =>
                                      'Bu oturuma erişimin yok.',
                                    QuestionsPhase.blocked =>
                                      'Bu oturum engellenmiş.',
                                    QuestionsPhase.closed => 'Oturum kapalı.',
                                    QuestionsPhase.complete =>
                                      'Üç soru tamamlandı.',
                                    _ => value.error == 'accessCheckFailed'
                                        ? 'Oturum erişimi doğrulanamadı.'
                                        : 'Sorular yüklenemedi.',
                                  },
                                  onRetry: value.phase ==
                                              QuestionsPhase.error ||
                                          value.phase == QuestionsPhase.empty
                                      ? () => ref
                                          .read(threeQuestionsProvider(key)
                                              .notifier)
                                          .refresh()
                                      : null);
                            }
                            return _QuestionContent(
                                key: ValueKey(
                                    (key, value.session!.currentQuestionIndex)),
                                sessionKey: key,
                                value: value);
                          },
                        ),
                      ],
                    )),
              ))),
    ));
  }
}

class _Status extends StatelessWidget {
  const _Status({required this.text, this.onRetry});
  final String text;
  final VoidCallback? onRetry;
  @override
  Widget build(BuildContext context) => NoxStatus(
      icon: Icons.help_outline_rounded,
      title: text,
      actionLabel: onRetry == null ? null : 'Tekrar dene',
      onAction: onRetry);
}

class _QuestionContent extends ConsumerStatefulWidget {
  const _QuestionContent(
      {super.key, required this.sessionKey, required this.value});
  final ThreeQuestionsKey sessionKey;
  final ThreeQuestionsState value;
  @override
  ConsumerState<_QuestionContent> createState() => _QuestionContentState();
}

class _QuestionContentState extends ConsumerState<_QuestionContent> {
  final _text = TextEditingController();
  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final value = widget.value;
    final session = value.session!;
    final answers = value.answers!;
    final controller =
        ref.read(threeQuestionsProvider(widget.sessionKey).notifier);
    final key = widget.sessionKey;
    final tone =
        noxToneOf(key.userUid == key.userAUid ? key.userBUid : key.userAUid);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(
            child: NoxSteps(done: session.currentQuestionIndex + 1, total: 3)),
        const SizedBox(width: 14),
        Text('${session.currentQuestionIndex + 1} / 3',
            style: Theme.of(context).textTheme.titleSmall),
      ]),
      const SizedBox(height: 16),
      for (var i = 0; i < session.questionIds.length; i++)
        _Question(
            number: i + 1,
            text: discoveryQuestionPool.questions
                .firstWhere((q) => q.id == session.questionIds[i])
                .text,
            tone: i == session.currentQuestionIndex ? tone : null,
            done: i < session.currentQuestionIndex),
      const SizedBox(height: 12),
      if (answers.areBothAnswered) ...[
        _Answer(
            label: 'Senin cevabın',
            text: answers.ownAnswer!.text,
            tone: tone.mine),
        const SizedBox(height: 12),
        _Answer(
            label: 'Karşı tarafın cevabı',
            text: answers.otherAnswer!.text,
            tone: tone),
        const SizedBox(height: 24),
        FilledButton(
            onPressed: value.busy ? null : controller.advance,
            child: const Text('Devam Et')),
      ] else if (answers.hasOwnAnswer) ...[
        _Answer(
            label: 'Senin cevabın',
            text: answers.ownAnswer!.text,
            tone: tone.mine),
        const SizedBox(height: 16),
        const Text('Karşı tarafın cevabı bekleniyor.',
            textAlign: TextAlign.center),
        TextButton(
            onPressed: value.busy ? null : controller.refresh,
            child: const Text('Yenile')),
      ] else ...[
        NoxSlab(
            tone: tone.mine,
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
            child: TextField(
                controller: _text,
                enabled: !value.busy,
                minLines: 3,
                maxLines: 6,
                maxLength: DiscoveryAnswer.maxLength,
                maxLengthEnforcement: MaxLengthEnforcement.none,
                textCapitalization: TextCapitalization.sentences,
                onChanged: (_) => setState(() {}),
                cursorColor: tone.mine.ink,
                style: noxVoice(
                    _text.text.isEmpty ? 'Cevabın' : _text.text, tone.mine.ink),
                decoration: InputDecoration(
                    labelText: 'Cevabın',
                    filled: false,
                    contentPadding: const EdgeInsets.only(top: 8, bottom: 8),
                    labelStyle:
                        NoxType.style(700, size: 16, color: tone.mine.ink),
                    counterStyle:
                        NoxType.style(600, size: 13, color: tone.mine.ink),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none))),
        const SizedBox(height: 20),
        FilledButton(
            onPressed: value.busy ||
                    _text.text.trim().isEmpty ||
                    _text.text.trim().length > DiscoveryAnswer.maxLength
                ? null
                : () => controller.submit(_text.text),
            child: const Text('Cevabı Gönder')),
        TextButton(
            onPressed: value.busy ? null : controller.refresh,
            child: const Text('Yenile')),
      ],
      if (value.busy)
        const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator())),
      if (value.error != null)
        const Padding(
            padding: EdgeInsets.only(top: 12),
            child: Text('İşlem tamamlanamadı. Tekrar deneyebilirsin.')),
    ]);
  }
}

/// The current question is a slab; the others wait as plain lines.
class _Question extends StatelessWidget {
  const _Question(
      {required this.number,
      required this.text,
      required this.tone,
      required this.done});
  final int number;
  final String text;
  final NoxTone? tone;
  final bool done;

  @override
  Widget build(BuildContext context) {
    final tone = this.tone;
    if (tone != null) {
      return Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: NoxSlab(
              tone: tone,
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 26),
              child: Text(text, style: NoxType.display(32, color: tone.ink))));
    }
    return Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
              width: 34,
              child: done
                  ? const Align(
                      alignment: Alignment.centerLeft,
                      child: Icon(Icons.check_rounded,
                          size: 22, color: NoxPalette.lime))
                  : Text('$number',
                      style: NoxType.style(800,
                          size: 16, height: 1.35, color: NoxPalette.muted))),
          Expanded(
              child: Text(text,
                  style:
                      const TextStyle(height: 1.35, color: NoxPalette.muted))),
        ]));
  }
}

class _Answer extends StatelessWidget {
  const _Answer({required this.label, required this.text, required this.tone});
  final String label, text;
  final NoxTone tone;
  @override
  Widget build(BuildContext context) => NoxSlab(
      tone: tone,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(label, style: NoxType.style(700, size: 14, color: tone.ink)),
        const SizedBox(height: 8),
        Text(text, style: noxVoice(text, tone.ink)),
      ]));
}
