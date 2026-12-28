import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/theme/nox_theme.dart';
import '../../../core/widgets/nox_verified.dart';
import '../../../core/widgets/nox_emblem.dart';
import '../../../core/widgets/nox_talk.dart';
import '../../../core/widgets/nox_ui.dart';
import '../../auth/application/auth_controller.dart';
import '../../onboarding/presentation/widgets/opening_theme.dart';
import '../application/discovery_controller.dart';
import '../application/hidden_chat_controller.dart';
import '../application/three_questions_controller.dart';
import '../../match/presentation/match_identity.dart';
import '../../safety/presentation/member_safety_actions.dart';
import '../../safety/presentation/message_care.dart';
import '../../voice/application/voice_controller.dart';
import '../../voice/presentation/voice_composer.dart';
import '../../voice/presentation/voice_player_row.dart';
import '../domain/discovery_conversation_repository.dart';
import '../domain/discovery_question_pool.dart';
import '../domain/public_profile.dart';
import 'profile_reveal_action.dart';
import 'public_profile_detail_page.dart';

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

  /// What they answered can become the next thing to talk about.
  Future<void> _openProfile(ThreeQuestionsKey key, String otherUid) async {
    PublicProfile? profile;
    try {
      profile = await ref.read(memberProfileProvider(otherUid).future);
    } catch (_) {
      // Shown as unavailable below.
    }
    if (!mounted) return;
    if (profile == null) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Profil şu anda açılamıyor.')));
      return;
    }
    final found = profile;
    final topic = await Navigator.of(context).push<String>(MaterialPageRoute(
        builder: (_) => PublicProfileDetailPage(
            profile: found, matched: true, canAsk: true)));
    if (!mounted || topic == null || _draftKey != key) return;
    final draft = _text.text.trimRight();
    final next = draft.isEmpty ? topic : '$draft $topic';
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
    final member = ref.watch(memberProfileProvider(otherUid)).valueOrNull;
    final access = ref.watch(matchIdentityProvider(key));
    final identity = chat.hasError || access.isLoading || access.hasError
        ? null
        : access.valueOrNull;
    return OpeningTheme(
        child: Scaffold(
      appBar: AppBar(
          leading: const NoxBack(),
          titleSpacing: 0,
          title: Semantics(
              button: true,
              hint: 'Profili gör',
              child: InkWell(
                  borderRadius: BorderRadius.circular(24),
                  onTap: () => _openProfile(key, otherUid),
                  child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(children: [
                        if (identity == null || identity.photos.isEmpty)
                          NoxEmblem(
                              uid: otherUid, avatar: member?.avatar, size: 40)
                        else
                          ClipOval(
                              child: Image.memory(identity.photos.first,
                                  width: 40,
                                  height: 40,
                                  cacheWidth: 120,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => NoxEmblem(
                                      uid: otherUid,
                                      avatar: member?.avatar,
                                      size: 40))),
                        const SizedBox(width: 12),
                        Expanded(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                              NoxName(watchMemberName(ref, otherUid),
                                  verified: watchMemberVerified(ref, otherUid),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleLarge
                                      ?.copyWith(fontSize: 19)),
                              Text(
                                  identity == null
                                      ? 'Profilini gör'
                                      : 'Fotoğraflar açık',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 12, color: NoxPalette.muted)),
                            ])),
                      ])))),
          actions: [
            MemberSafetyActions(otherUid: otherUid, canEndMatch: true)
          ]),
      body: NoxBackdrop(
          child: chat.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) {
          final questions = error is DiscoveryConversationFailure &&
              error.code == 'questions';
          return Center(
              child: SingleChildScrollView(
                  child: Column(children: [
            NoxStatus(
                icon: Icons.lock_outline_rounded,
                title: switch (error) {
                  DiscoveryConversationFailure(code: 'closed') =>
                    'Oturum kapalı.',
                  DiscoveryConversationFailure(code: 'blocked') =>
                    'Bu oturum engellenmiş.',
                  DiscoveryConversationFailure(code: 'notParticipant') =>
                    'Bu oturuma erişimin yok.',
                  DiscoveryConversationFailure(code: 'questions') =>
                    'Üç Soru henüz tamamlanmadı.',
                  _ => 'Sohbete erişilemedi.'
                },
                primary: true,
                actionLabel: questions ? 'Üç Soru' : null,
                onAction: () => context.pushReplacement(Uri(
                        path: '/discovery/sessions/${widget.sessionId}/questions',
                        queryParameters: {
                          'userA': widget.userAUid,
                          'userB': widget.userBUid
                        }).toString())),
            TextButton(
                onPressed: () => ref.invalidate(hiddenChatProvider(key)),
                child: const Text('Tekrar dene'))
          ])));
        },
        data: (value) => LayoutBuilder(
            builder: (context, box) => Column(children: [
                  Expanded(
                      child: ListView(
                          reverse: true,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          children: [
                        if (value.messages.isEmpty)
                          const NoxStatus(
                              icon: Icons.waving_hand_outlined,
                              title: 'Henüz mesaj yok.',
                              body:
                                  'İlk adımı sen at. Aklına gelmezse “Soru öner” yardım eder.'),
                        // The list runs upwards: the note comes first.
                        for (final message in value.messages) ...[
                          if (message.senderUid != key.userUid)
                            MessageCare(
                                key: ValueKey('care-${message.id}'),
                                text: message.text,
                                otherUid: otherUid),
                          NoxMessage(
                              tone: noxToneOf(otherUid),
                              text: message.text,
                              content: message.voice == null
                                  ? null
                                  : VoicePlayerRow(
                                      id: message.id,
                                      seconds: message.voice!,
                                      load: () => ref
                                              .read(voiceApiProvider)
                                              .load((
                                            session: widget.sessionId,
                                            id: message.id
                                          ))),
                              time: message.createdAt,
                              own: message.senderUid == key.userUid),
                        ],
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
                    Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: Text(
                            value.error == 'tooFast'
                                ? AppLocalizations.of(context).careTooFast
                                : 'İşlem tamamlanamadı. Tekrar deneyebilirsin.',
                            style: const TextStyle(color: NoxPalette.danger))),
                  if (member?.away ?? false)
                    Padding(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
                        child: Text(
                            AppLocalizations.of(context)
                                .awayMatch(member!.nameOr(true)),
                            style: const TextStyle(color: NoxPalette.muted))),
                  ConstrainedBox(
                      constraints:
                          BoxConstraints(maxHeight: box.maxHeight * .75),
                      child: SingleChildScrollView(
                          reverse: true,
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                ProfileRevealAction(sessionKey: key),
                                Align(
                                    alignment: Alignment.centerLeft,
                                    child: TextButton.icon(
                                        onPressed:
                                            value.sending ? null : _suggest,
                                        icon:
                                            const Icon(Icons.lightbulb_outline),
                                        label: const Text('Soru öner'))),
                                VoiceComposer(
                                    key: ValueKey(key),
                                    open: value.revealed,
                                    onSendVoice: (audio) => ref
                                        .read(hiddenChatProvider(key).notifier)
                                        .sendVoice(audio),
                                    controller: _text,
                                    hint: 'Sözünü söyle…',
                                    maxLength: 1000,
                                    sending: value.sending,
                                    onChanged: (_) => setState(() {}),
                                    onSend: _text.text.trim().isEmpty ||
                                            _text.text.trim().length > 1000
                                        ? null
                                        : () async {
                                            if (!await confirmMessage(
                                                    context, _text.text) ||
                                                !mounted ||
                                                _draftKey != key) return;
                                            final sent = await ref
                                                .read(hiddenChatProvider(key)
                                                    .notifier)
                                                .send(_text.text);
                                            if (mounted &&
                                                sent &&
                                                _draftKey == key) _text.clear();
                                          }),
                              ]))),
                ])),
      )),
    ));
  }
}
