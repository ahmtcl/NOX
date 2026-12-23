import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../auth/application/auth_controller.dart';
import '../../onboarding/presentation/widgets/opening_theme.dart';
import '../../splash/presentation/welcome_page.dart';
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
      appBar: AppBar(
          backgroundColor: WelcomePage.cream,
          foregroundColor: WelcomePage.navy,
          actions: [
            MemberSafetyActions(
                otherUid: key.userUid == userAUid ? userBUid : userAUid,
                canEndMatch: true)
          ]),
      body: Stack(children: [
        const Positioned.fill(child: WelcomeBackground()),
        SafeArea(
            child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Center(
                  child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 440),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text('Üç Soru',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  fontFamily: 'serif',
                                  fontSize: 30,
                                  color: WelcomePage.navy)),
                          const SizedBox(height: 24),
                          state.when(
                            loading: () => const Center(
                                child: CircularProgressIndicator()),
                            error: (_, __) => _Status(
                                text: 'Sorular yüklenemedi.',
                                onRetry: () => ref
                                    .read(threeQuestionsProvider(key).notifier)
                                    .refresh()),
                            data: (value) {
                              if (value.phase == QuestionsPhase.complete) {
                                return Column(children: [
                                  const Text('Üç soru tamamlandı.'),
                                  const SizedBox(height: 24),
                                  FilledButton(
                                      onPressed: () => context.go(
                                          discoverySessionLocation(
                                              value.session!)),
                                      child: const Text('Gizli Sohbete Geç'))
                                ]);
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
                                  key: ValueKey((
                                    key,
                                    value.session!.currentQuestionIndex
                                  )),
                                  sessionKey: key,
                                  value: value);
                            },
                          ),
                        ],
                      )),
                ))),
      ]),
    ));
  }
}

class _Status extends StatelessWidget {
  const _Status({required this.text, this.onRetry});
  final String text;
  final VoidCallback? onRetry;
  @override
  Widget build(BuildContext context) => Column(children: [
        Text(text, textAlign: TextAlign.center),
        if (onRetry != null)
          TextButton(onPressed: onRetry, child: const Text('Tekrar dene')),
      ]);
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
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (var i = 0; i < session.questionIds.length; i++)
        Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
                color: WelcomePage.cream,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                    color: i == session.currentQuestionIndex
                        ? WelcomePage.navy
                        : const Color(0xFFE5DAD3))),
            child: Row(children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: const BoxDecoration(
                  color: Color(0xFFF5D5BF),
                  shape: BoxShape.circle,
                ),
                child: Text('${i + 1}',
                    style: const TextStyle(fontFamily: 'serif', fontSize: 24)),
              ),
              const SizedBox(width: 16),
              Expanded(
                  child: Text(discoveryQuestionPool.questions
                      .firstWhere((q) => q.id == session.questionIds[i])
                      .text)),
            ])),
      Text('${session.currentQuestionIndex + 1} / 3',
          textAlign: TextAlign.center),
      const SizedBox(height: 20),
      if (answers.areBothAnswered) ...[
        Text('Senin cevabın: ${answers.ownAnswer!.text}'),
        const SizedBox(height: 16),
        Text('Karşı tarafın cevabı: ${answers.otherAnswer!.text}'),
        const SizedBox(height: 24),
        FilledButton(
            onPressed: value.busy ? null : controller.advance,
            child: const Text('Devam Et')),
      ] else if (answers.hasOwnAnswer) ...[
        const Text('Karşı tarafın cevabı bekleniyor.',
            textAlign: TextAlign.center),
        TextButton(
            onPressed: value.busy ? null : controller.refresh,
            child: const Text('Yenile')),
      ] else ...[
        TextField(
            controller: _text,
            enabled: !value.busy,
            minLines: 3,
            maxLines: 6,
            maxLength: DiscoveryAnswer.maxLength,
            maxLengthEnforcement: MaxLengthEnforcement.none,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(labelText: 'Cevabın')),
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
