import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../auth/application/auth_controller.dart';
import '../../onboarding/presentation/widgets/opening_theme.dart';
import '../../splash/presentation/welcome_page.dart';
import '../application/hidden_chat_controller.dart';
import '../application/three_questions_controller.dart';
import '../../match/presentation/match_identity.dart';
import '../../safety/presentation/member_safety_actions.dart';
import '../domain/anonymous_alias.dart';
import '../domain/discovery_conversation_repository.dart';
import '../domain/discovery_question_pool.dart';
import 'profile_reveal_action.dart';

class HiddenChatPage extends ConsumerStatefulWidget {
  const HiddenChatPage(
      {super.key,
      required this.sessionId,
      required this.userAUid,
      required this.userBUid});
  final String sessionId, userAUid, userBUid;
  @override
  ConsumerState<HiddenChatPage> createState() => _HiddenChatPageState();
}

class _HiddenChatPageState extends ConsumerState<HiddenChatPage> {
  final _text = TextEditingController();
  ThreeQuestionsKey? _draftKey;
  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  /// Fills the composer with a question; the member still decides to send it.
  void _suggest() {
    final questions = discoveryQuestionPool.questions;
    final next = questions[Random().nextInt(questions.length)].text;
    setState(() => _text.value = TextEditingValue(
        text: next, selection: TextSelection.collapsed(offset: next.length)));
  }

  @override
  void didUpdateWidget(HiddenChatPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sessionId != widget.sessionId) _text.clear();
  }

  @override
  Widget build(BuildContext context) {
    final ThreeQuestionsKey key = (
      sessionId: widget.sessionId,
      userAUid: widget.userAUid,
      userBUid: widget.userBUid,
      userUid: ref.watch(authControllerProvider).user?.id ?? ''
    );
    final chat = ref.watch(hiddenChatProvider(key));
    if (_draftKey != null && _draftKey != key) _text.clear();
    _draftKey = key;
    final otherUid =
        key.userUid == widget.userAUid ? widget.userBUid : widget.userAUid;
    final access = ref.watch(matchIdentityProvider(key));
    final identity = chat.hasError || access.isLoading || access.hasError
        ? null
        : access.valueOrNull;
    return OpeningTheme(
        child: Scaffold(
      appBar: AppBar(
          backgroundColor: WelcomePage.cream,
          foregroundColor: WelcomePage.navy,
          title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(identity?.profile.displayName ?? anonymousAlias(otherUid),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontFamily: 'serif')),
                Text(identity == null ? 'Gizli Sohbet' : 'Profil açıldı',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12)),
              ]),
          actions: [
            MemberSafetyActions(otherUid: otherUid, canEndMatch: true)
          ]),
      body: Stack(children: [
        const Positioned.fill(child: WelcomeBackground()),
        SafeArea(
            child: chat.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(children: [
                Text(switch (error) {
                  DiscoveryConversationFailure(code: 'closed') =>
                    'Oturum kapalı.',
                  DiscoveryConversationFailure(code: 'blocked') =>
                    'Bu oturum engellenmiş.',
                  DiscoveryConversationFailure(code: 'notParticipant') =>
                    'Bu oturuma erişimin yok.',
                  DiscoveryConversationFailure(code: 'questions') =>
                    'Üç Soru henüz tamamlanmadı.',
                  _ => 'Sohbete erişilemedi.'
                }),
                if (error is DiscoveryConversationFailure &&
                    error.code == 'questions')
                  TextButton(
                      onPressed: () => context.go(Uri(
                              path:
                                  '/discovery/sessions/${widget.sessionId}/questions',
                              queryParameters: {
                                'userA': widget.userAUid,
                                'userB': widget.userBUid
                              }).toString()),
                      child: const Text('Üç Soru')),
                TextButton(
                    onPressed: () => ref.invalidate(hiddenChatProvider(key)),
                    child: const Text('Tekrar dene'))
              ])),
          data: (value) => Column(children: [
            Expanded(
                child: ListView(
                    reverse: true,
                    padding: const EdgeInsets.all(20),
                    children: [
                  if (value.messages.isEmpty)
                    const Text('Henüz mesaj yok.', textAlign: TextAlign.center),
                  for (final message in value.messages)
                    Align(
                        alignment: message.senderUid == key.userUid
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        child: Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.all(16),
                            constraints: const BoxConstraints(maxWidth: 360),
                            decoration: BoxDecoration(
                                color: message.senderUid == key.userUid
                                    ? const Color(0xFFE7E3F3)
                                    : WelcomePage.cream,
                                borderRadius: BorderRadius.circular(20)),
                            child: Text(message.text))),
                  if (value.cursor != null)
                    TextButton(
                        onPressed: value.loadingOlder
                            ? null
                            : () => ref
                                .read(hiddenChatProvider(key).notifier)
                                .loadOlder(),
                        child: Text(value.loadingOlder
                            ? 'Yükleniyor…'
                            : 'Önceki mesajlar')),
                ])),
            if (value.error != null)
              const Text('İşlem tamamlanamadı. Tekrar deneyebilirsin.'),
            Flexible(
                child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ProfileRevealAction(sessionKey: key),
                          Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton.icon(
                                  onPressed: value.sending ? null : _suggest,
                                  icon: const Icon(Icons.lightbulb_outline),
                                  label: const Text('Soru öner'))),
                          TextField(
                              controller: _text,
                              enabled: !value.sending,
                              minLines: 1,
                              maxLines: 3,
                              maxLength: 1000,
                              maxLengthEnforcement: MaxLengthEnforcement.none,
                              onChanged: (_) => setState(() {}),
                              decoration:
                                  const InputDecoration(labelText: 'Mesajın')),
                          FilledButton(
                              onPressed: value.sending ||
                                      _text.text.trim().isEmpty ||
                                      _text.text.trim().length > 1000
                                  ? null
                                  : () async {
                                      final sent = await ref
                                          .read(
                                              hiddenChatProvider(key).notifier)
                                          .send(_text.text);
                                      if (mounted && sent && _draftKey == key)
                                        _text.clear();
                                    },
                              child: Text(
                                  value.sending ? 'Gönderiliyor…' : 'Gönder'))
                        ]))),
          ]),
        ))
      ]),
    ));
  }
}
