import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/chat_controller.dart';
import '../domain/chat_message.dart';
import '../domain/chat_repository.dart';
import '../../match/presentation/match_identity.dart';
import '../../onboarding/presentation/widgets/opening_theme.dart';
import '../../splash/presentation/welcome_page.dart';
import '../../safety/presentation/member_safety_actions.dart';
import '../../discovery/domain/anonymous_alias.dart';

bool _accessFailed(ChatState state) =>
    state.error != null &&
    !(state.error is ChatFailure &&
        (state.error as ChatFailure).code == 'networkError');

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
    final access = ref.watch(matchIdentityProvider(matchIdentityKey(
        session.userAUid, session.userBUid, session.currentUserUid)));
    final identity =
        !_accessFailed(state) && !access.isLoading && !access.hasError
            ? access.valueOrNull
            : null;
    return OpeningTheme(
        child: Scaffold(
      appBar: AppBar(
        backgroundColor: WelcomePage.cream,
        foregroundColor: WelcomePage.navy,
        leading: const BackButton(),
        title: Text(
            identity?.profile.displayName ?? anonymousAlias(session.otherUid),
            style: const TextStyle(fontFamily: 'serif'),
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
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Text('Sohbet şu anda yüklenemiyor.'),
            ),
          _Composer(
            controller: _textController,
            isSending: state.isSending,
            enabled: state.conversation != null && !_accessFailed(state),
            onSend: () => _send(state),
          ),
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
      padding: const EdgeInsets.all(16),
      children: [
        for (final message in state.messages)
          _MessageItem(
            message: message,
            isOwn: message.senderUid == session.currentUserUid,
          ),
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

class _MessageItem extends StatelessWidget {
  const _MessageItem({required this.message, required this.isOwn});

  final ChatMessage message;
  final bool isOwn;

  @override
  Widget build(BuildContext context) => Align(
        alignment: isOwn ? Alignment.centerRight : Alignment.centerLeft,
        child: Semantics(
          label: isOwn ? 'Benim mesajım' : 'Karşı tarafın mesajı',
          child: Container(
            constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width * .78),
            margin: const EdgeInsets.symmetric(vertical: 6),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
                color: isOwn ? WelcomePage.navy : const Color(0xFFF3EBE5),
                borderRadius: BorderRadius.circular(20)),
            child: Column(
              crossAxisAlignment:
                  isOwn ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                Text(message.text,
                    style: TextStyle(
                        color: isOwn ? Colors.white : WelcomePage.navy)),
                if (message.createdAt != null)
                  Text(
                    TimeOfDay.fromDateTime(message.createdAt!).format(context),
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: isOwn ? Colors.white70 : WelcomePage.navy),
                  ),
              ],
            ),
          ),
        ),
      );
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.isSending,
    required this.enabled,
    required this.onSend,
  });

  final TextEditingController controller;
  final bool isSending;
  final bool enabled;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                enabled: enabled && !isSending,
                minLines: 1,
                maxLines: 3,
                decoration: InputDecoration(
                    hintText: 'Mesaj yaz',
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(28)),
                    enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(28),
                        borderSide:
                            const BorderSide(color: Color(0xFFE5DAD3)))),
                onSubmitted: (_) => onSend(),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              key: const ValueKey('send-message'),
              tooltip: 'Gönder',
              onPressed: enabled && !isSending ? onSend : null,
              icon: isSending
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.send),
            ),
          ],
        ),
      );
}
