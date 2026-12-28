import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../core/widgets/nox_emblem.dart';
import '../../../core/widgets/nox_verified.dart';
import '../../../core/widgets/nox_talk.dart';
import '../application/chat_controller.dart';
import '../domain/chat_repository.dart';
import '../../onboarding/presentation/widgets/opening_theme.dart';
import '../../safety/presentation/member_safety_actions.dart';
import '../../safety/presentation/message_care.dart';
import '../../discovery/application/discovery_controller.dart';

bool _accessFailed(ChatState state) =>
    state.error != null &&
    !(state.error is ChatFailure &&
        const ['networkError', 'tooFast']
            .contains((state.error as ChatFailure).code));

bool _tooFast(ChatState state) =>
    state.error is ChatFailure &&
    (state.error as ChatFailure).code == 'tooFast';

class ChatRouteArgs {
  const ChatRouteArgs({
    required this.session,
    required this.otherUserName,
  });

  final ChatSession session;
  final String otherUserName;
}

class ChatPage extends ConsumerStatefulWidget {
  const ChatPage({super.key, required this.args});

  final ChatRouteArgs args;

  @override
  ConsumerState<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends ConsumerState<ChatPage> {
  final _textController = TextEditingController();

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  Future<void> _send(ChatState state) async {
    final text = _textController.text.trim();
    if (text.isEmpty || state.isSending || _accessFailed(state)) return;
    if (!await confirmMessage(context, text) || !mounted) return;
    await ref
        .read(chatControllerProvider(widget.args.session).notifier)
        .sendMessage(text);
    if (mounted &&
        ref.read(chatControllerProvider(widget.args.session)).error == null) {
      _textController.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(chatControllerProvider(widget.args.session));
    final session = widget.args.session;
    return OpeningTheme(
        child: Scaffold(
      appBar: AppBar(
        leading: const BackButton(),
        title: NoxName(watchMemberName(ref, session.otherUid),
            verified: watchMemberVerified(ref, session.otherUid),
            maxLines: 1,
            overflow: TextOverflow.ellipsis),
        actions: [
          MemberSafetyActions(otherUid: session.otherUid, canEndMatch: true)
        ],
      ),
      body: SafeArea(
          child: Column(
        children: [
          Expanded(child: _Body(session: widget.args.session, state: state)),
          if (state.error != null && !state.isLoading)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(_tooFast(state)
                  ? AppLocalizations.of(context).careTooFast
                  : 'Sohbet şu anda yüklenemiyor.'),
            ),
          if (ref.watch(memberProfileProvider(session.otherUid)).valueOrNull
              case final member? when member.away)
            Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(AppLocalizations.of(context)
                    .awayMatch(member.nameOr(true)))),
          Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: NoxComposer(
                controller: _textController,
                hint: 'Sözünü söyle…',
                sendKey: const ValueKey('send-message'),
                sending: state.isSending,
                enabled: state.conversation != null && !_accessFailed(state),
                onSend: () => _send(state),
              )),
        ],
      )),
    ));
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.session, required this.state});

  final ChatSession session;
  final ChatState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (state.isLoading)
      return const Center(child: CircularProgressIndicator());
    if (_accessFailed(state) ||
        (state.error != null && state.conversation == null)) {
      return Center(
        child: FilledButton(
          onPressed: () =>
              ref.read(chatControllerProvider(session).notifier).retry(),
          child: const Text('Tekrar dene'),
        ),
      );
    }
    if (state.messages.isEmpty) {
      return const Center(child: Text('Henüz mesaj yok.'));
    }
    // Messages arrive newest first; a reversed list keeps the latest one at the
    // bottom, next to the composer.
    return ListView(
      reverse: true,
      padding: const EdgeInsets.symmetric(vertical: 12),
      children: [
        // The list runs upwards: the note comes first.
        for (final message in state.messages) ...[
          if (message.senderUid != session.currentUserUid)
            MessageCare(
                key: ValueKey('care-${message.messageId}'),
                text: message.text,
                otherUid: session.otherUid),
          Semantics(
            label: message.senderUid == session.currentUserUid
                ? 'Benim mesajım'
                : 'Karşı tarafın mesajı',
            child: NoxMessage(
                text: message.text,
                time: message.createdAt,
                tone: noxToneOf(session.otherUid),
                own: message.senderUid == session.currentUserUid),
          ),
        ],
        if (state.hasMore)
          Center(
            child: TextButton(
              onPressed: state.isLoadingMore
                  ? null
                  : () => ref
                      .read(chatControllerProvider(session).notifier)
                      .loadMore(),
              child: Text(state.isLoadingMore
                  ? 'Yükleniyor...'
                  : 'Daha eski mesajları yükle'),
            ),
          ),
      ],
    );
  }
}
