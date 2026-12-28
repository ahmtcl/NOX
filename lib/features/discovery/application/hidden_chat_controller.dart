import 'dart:async';
import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../safety/application/safety_controller.dart';
import '../data/firestore_discovery_conversation_repository.dart';
import '../domain/discovery_conversation_repository.dart';
import '../domain/discovery_conversation.dart';
import '../domain/discovery_chat_message.dart';
import '../domain/discovery_session.dart';
import '../../voice/application/voice_controller.dart';
import 'three_questions_controller.dart';

final discoveryConversationRepositoryProvider =
    Provider<DiscoveryConversationRepository>(
        (ref) => FirestoreDiscoveryConversationRepository());

class HiddenChatState {
  const HiddenChatState(
      {required this.conversation,
      required this.messages,
      this.revealed = false,
      this.cursor,
      this.sending = false,
      this.loadingOlder = false,
      this.error});
  final DiscoveryConversation conversation;
  final List<DiscoveryChatMessage> messages;
  final Object? cursor;

  /// Both agreed to see each other, which opens voices too.
  final bool revealed;
  final bool sending, loadingOlder;
  final String? error;
}

final hiddenChatProvider = AsyncNotifierProvider.autoDispose
    .family<HiddenChatController, HiddenChatState, ThreeQuestionsKey>(
        HiddenChatController.new);

class HiddenChatController
    extends AutoDisposeFamilyAsyncNotifier<HiddenChatState, ThreeQuestionsKey> {
  late ThreeQuestionsKey _key;
  StreamSubscription<List<DiscoveryChatMessage>>? _subscription;
  StreamSubscription<DiscoverySession?>? _sessionSubscription;
  bool _disposed = false, _sending = false, _paging = false, _terminal = false;
  bool _revealed = false;
  Object? _terminalError;
  final _messages = <String, DiscoveryChatMessage>{};
  Object? _cursor;
  late DiscoveryConversation _conversation;

  @override
  Future<HiddenChatState> build(ThreeQuestionsKey key) async {
    _key = key;
    ref.onDispose(() {
      _disposed = true;
      _subscription?.cancel();
      _sessionSubscription?.cancel();
    });
    final session = await _access();
    _revealed = session.status == DiscoverySessionStatus.revealed;
    final repository = ref.read(discoveryConversationRepositoryProvider);
    _conversation = await repository.createConversationIfNeeded(
        session: session, userUid: key.userUid);
    if (_conversation.sessionId != session.id ||
        _conversation.userAUid != session.userAUid ||
        _conversation.userBUid != session.userBUid)
      throw const DiscoveryConversationFailure('notParticipant');
    final page = await repository.getMessages(
        conversationId: _conversation.id, userUid: key.userUid);
    if (_disposed) throw const DiscoveryConversationFailure('disposed');
    _merge(page.messages);
    _cursor = page.cursor;
    _subscription = repository
        .watchMessages(conversationId: _conversation.id, userUid: key.userUid)
        .listen((messages) {
      if (_disposed || _terminal) return;
      try {
        _merge(messages);
        state = AsyncData(_value());
      } catch (error, stack) {
        _fail(error, stack);
      }
    }, onError: (Object error, StackTrace stack) => _fail(error, stack));
    _sessionSubscription = ref
        .read(discoverySessionRepositoryProvider)
        .watchSession(key.userAUid, key.userBUid)
        .listen((session) {
      if (session == null ||
          session.id != key.sessionId ||
          session.userAUid != _conversation.userAUid ||
          session.userBUid != _conversation.userBUid) {
        _fail(const DiscoveryConversationFailure('notParticipant'),
            StackTrace.current);
      } else if (session.status == DiscoverySessionStatus.closed) {
        _fail(const DiscoveryConversationFailure('closed'), StackTrace.current);
      } else if (!_revealed &&
          session.status == DiscoverySessionStatus.revealed) {
        _revealed = true;
        if (state.hasValue && !_terminal) state = AsyncData(_value());
      }
    }, onError: (Object error, StackTrace stack) => _fail(error, stack));
    if (_terminal) throw _terminalError!;
    return _value();
  }

  Future<DiscoverySession> _access() async {
    if (_key.userUid.isEmpty ||
        (_key.userUid != _key.userAUid && _key.userUid != _key.userBUid) ||
        _key.sessionId != DiscoverySession.idFor(_key.userAUid, _key.userBUid))
      throw const DiscoveryConversationFailure('notParticipant');
    final other = _key.userUid == _key.userAUid ? _key.userBUid : _key.userAUid;
    if ((await ref
            .read(safetyRepositoryProvider)
            .getBlockedUserIds(_key.userUid))
        .contains(other)) throw const DiscoveryConversationFailure('blocked');
    final session = await ref
        .read(discoverySessionRepositoryProvider)
        .getSession(_key.userAUid, _key.userBUid);
    if (session == null ||
        session.id != _key.sessionId ||
        {session.userAUid, session.userBUid}
            .difference({_key.userAUid, _key.userBUid}).isNotEmpty)
      throw const DiscoveryConversationFailure('notParticipant');
    if (session.status == DiscoverySessionStatus.closed)
      throw const DiscoveryConversationFailure('closed');
    if (session.status == DiscoverySessionStatus.questions)
      throw const DiscoveryConversationFailure('questions');
    return session;
  }

  void _merge(List<DiscoveryChatMessage> messages) {
    if (messages.any((m) =>
        m.conversationId != _conversation.id ||
        (m.senderUid != _conversation.userAUid &&
            m.senderUid != _conversation.userBUid)))
      throw const DiscoveryConversationFailure('invalidConversation');
    for (final message in messages) {
      if (message.createdAt == null && _messages[message.id]?.createdAt != null)
        continue;
      _messages[message.id] = message;
    }
  }

  HiddenChatState _value({String? error}) => HiddenChatState(
      conversation: _conversation,
      messages: List.unmodifiable(_messages.values.toList()
        ..sort((a, b) {
          final order = (b.createdAt ?? DateTime(1970))
              .compareTo(a.createdAt ?? DateTime(1970));
          return order == 0 ? b.id.compareTo(a.id) : order;
        })),
      cursor: _cursor,
      revealed: _revealed,
      sending: _sending,
      loadingOlder: _paging,
      error: error);
  void _fail(Object error, StackTrace stack) {
    if (_disposed) return;
    _terminal = true;
    _terminalError = error;
    _messages.clear();
    _subscription?.cancel();
    _sessionSubscription?.cancel();
    state = AsyncError(error, stack);
  }

  Future<bool> send(String text) async =>
      text.trim().isNotEmpty &&
      text.trim().length <= DiscoveryChatMessage.maxLength &&
      await _deliver(() => ref
          .read(discoveryConversationRepositoryProvider)
          .sendMessage(
              conversation: _conversation,
              senderUid: _key.userUid,
              text: text));

  Future<bool> sendVoice(Uint8List audio) => _deliver(() =>
      ref.read(voiceApiProvider).send(_conversation, _key.userUid, audio));

  Future<bool> _deliver(Future<DiscoveryChatMessage> Function() write) async {
    if (_disposed || _terminal || _sending || !state.hasValue) return false;
    _sending = true;
    state = AsyncData(_value());
    try {
      await _access();
      final message = await write();
      if (_disposed || _terminal) return false;
      _merge([message]);
      _sending = false;
      state = AsyncData(_value());
      return true;
    } catch (error, stack) {
      final tooFast =
          error is DiscoveryConversationFailure && error.code == 'tooFast';
      if (!_disposed && !_terminal) {
        try {
          await _access();
          if (!_disposed && !_terminal) {
            _sending = false;
            state =
                AsyncData(_value(error: tooFast ? 'tooFast' : 'sendFailed'));
          }
        } catch (accessError, accessStack) {
          _fail(accessError, accessStack);
        }
        // Permission errors are terminal even if a cached session is readable.
        if (error is DiscoveryConversationFailure &&
            !tooFast &&
            error.code != 'networkError') _fail(error, stack);
      }
      return false;
    } finally {
      _sending = false;
    }
  }

  Future<void> loadOlder() async {
    if (_disposed || _terminal || _paging || _cursor == null || !state.hasValue)
      return;
    _paging = true;
    state = AsyncData(_value());
    try {
      await _access();
      final page = await ref
          .read(discoveryConversationRepositoryProvider)
          .getMessages(
              conversationId: _conversation.id,
              userUid: _key.userUid,
              cursor: _cursor);
      if (_disposed || _terminal) return;
      _merge(page.messages);
      _cursor = page.cursor;
      _paging = false;
      state = AsyncData(_value());
    } catch (error, stack) {
      if (error is DiscoveryConversationFailure &&
          error.code == 'networkError') {
        if (!_disposed && !_terminal) {
          _paging = false;
          state = AsyncData(_value(error: 'loadFailed'));
        }
      } else {
        _fail(error, stack);
      }
    } finally {
      _paging = false;
    }
  }
}
