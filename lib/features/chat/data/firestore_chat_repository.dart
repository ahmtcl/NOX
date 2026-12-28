import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../domain/chat_message.dart';
import '../domain/chat_repository.dart';
import '../domain/conversation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../match/data/normal_match_chat_api.dart';
import '../../safety/data/firestore_safety_repository.dart';
import '../../safety/data/message_rate.dart';
import '../../safety/domain/safety_repository.dart';

class FirestoreChatRepository implements ChatRepository {
  FirestoreChatRepository(
      {FirebaseFirestore? firestore,
      NormalMatchChatApi? serverApi,
      String? Function()? currentUserUid,
      SafetyRepository? safety,
      MessageWriter? writer})
      : _writer = writer,
        _firestore = firestore ?? FirebaseFirestore.instance,
        _server = serverApi ?? CallableNormalMatchChatApi(),
        _currentUid =
            currentUserUid ?? (() => FirebaseAuth.instance.currentUser?.uid),
        _safety = safety ?? FirestoreSafetyRepository();
  final FirebaseFirestore _firestore;
  final NormalMatchChatApi _server;
  final String? Function() _currentUid;
  final SafetyRepository _safety;
  final MessageWriter? _writer;

  @override
  Future<Conversation?> getConversationForMatch(
      String userAUid, String userBUid) async {
    try {
      final id = Conversation.idFor(userAUid, userBUid);
      final doc = await _firestore
          .collection('conversations')
          .doc(id)
          .get(const GetOptions(source: Source.server));
      if (!doc.exists) return null;
      final value = _conversationFrom(doc.data()!);
      if (value.conversationId != id)
        throw const ChatFailure('invalidConversation');
      return value;
    } on FirebaseException catch (e) {
      throw ChatFailure(
          e.code == 'unavailable' ? 'networkError' : 'loadFailed');
    }
  }

  @override
  Future<Conversation> createConversationIfNeeded(
      String userAUid, String userBUid) async {
    if (userAUid.isEmpty || userBUid.isEmpty || userAUid == userBUid)
      throw const ChatFailure('invalidConversation');
    final caller = _currentUid();
    if (caller == null || (caller != userAUid && caller != userBUid))
      throw const ChatFailure('accessDenied');
    try {
      final blocked = await _safety.getBlockedUserIds(caller);
      if (blocked.contains(caller == userAUid ? userBUid : userAUid))
        throw const ChatFailure('blocked');
      return await _server.createConversation(userAUid, userBUid);
    } on NormalBackendFailure catch (e) {
      throw ChatFailure(e.code);
    } on SafetyFailure catch (e) {
      throw ChatFailure(
          e.code == 'networkError' ? 'networkError' : 'accessCheckFailed');
    } on FirebaseException {
      throw const ChatFailure('accessCheckFailed');
    }
  }

  @override
  Future<ChatMessage> sendMessage(
      String conversationId, String senderUid, String text) async {
    if (conversationId.isEmpty) throw const ChatFailure('invalidMessage');
    final conversationRef =
        _firestore.collection('conversations').doc(conversationId);
    final messageRef = conversationRef.collection('messages').doc();
    final message =
        _messageFor(messageRef.id, conversationId, senderUid, text.trim());
    try {
      final snapshot =
          await conversationRef.get(const GetOptions(source: Source.server));
      if (!snapshot.exists) throw const ChatFailure('conversationNotFound');
      final conversation = _conversationFrom(snapshot.data()!);
      if (conversation.conversationId != conversationId ||
          conversation.matchId != conversationId) {
        throw const ChatFailure('invalidConversation');
      }
      if (senderUid != conversation.userAUid &&
          senderUid != conversation.userBUid) {
        throw const ChatFailure('notParticipant');
      }
      await (_writer ?? MessageRate(_firestore).write)(senderUid, messageRef, {
        ...message.toFirestore(),
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      return message;
    } on MessageTooFast {
      throw const ChatFailure('tooFast');
    } on FirebaseException catch (e) {
      throw ChatFailure(
          e.code == 'unavailable' ? 'networkError' : 'saveFailed');
    }
  }

  @override
  Future<ChatMessagePage> getMessages(String conversationId,
      {required String currentUserUid,
      Object? cursor,
      int pageSize = 30}) async {
    if (conversationId.isEmpty || currentUserUid.isEmpty) {
      throw const ChatFailure('invalidConversation');
    }
    if (pageSize <= 0 || pageSize > 100) {
      throw const ChatFailure('invalidPageSize');
    }
    DocumentSnapshot<Object?>? firestoreCursor;
    if (cursor != null) {
      if (cursor is! DocumentSnapshot<Object?>) {
        throw const ChatFailure('invalidCursor');
      }
      firestoreCursor = cursor;
    }
    final conversationRef =
        _firestore.collection('conversations').doc(conversationId);
    try {
      final snapshot =
          await conversationRef.get(const GetOptions(source: Source.server));
      if (!snapshot.exists) throw const ChatFailure('conversationNotFound');
      final conversation = _conversationFrom(snapshot.data()!);
      if (conversation.conversationId != conversationId ||
          conversation.matchId != conversationId) {
        throw const ChatFailure('invalidConversation');
      }
      if (currentUserUid != conversation.userAUid &&
          currentUserUid != conversation.userBUid) {
        throw const ChatFailure('notParticipant');
      }
      Query<Map<String, dynamic>> query = conversationRef
          .collection('messages')
          .orderBy('createdAt', descending: true)
          .limit(pageSize);
      if (firestoreCursor != null) {
        query = query.startAfterDocument(firestoreCursor);
      }
      final result = await query.get(const GetOptions(source: Source.server));
      final messages = <ChatMessage>[];
      for (final document in result.docs) {
        try {
          messages.add(ChatMessage.fromFirestore(document.data()));
        } on ArgumentError {
          throw const ChatFailure('invalidMessage');
        } on FormatException {
          throw const ChatFailure('invalidMessage');
        } on TypeError {
          throw const ChatFailure('invalidMessage');
        }
      }
      return ChatMessagePage(
          messages: messages,
          cursor: result.docs.length == pageSize ? result.docs.last : null);
    } on FirebaseException catch (e) {
      throw ChatFailure(
          e.code == 'unavailable' ? 'networkError' : 'loadFailed');
    }
  }

  @override
  Stream<List<ChatMessage>> watchMessages(
      String conversationId, String currentUserUid) async* {
    if (conversationId.isEmpty || currentUserUid.isEmpty)
      throw const ChatFailure('invalidConversation');
    final parent = _firestore.collection('conversations').doc(conversationId);
    final events = StreamController<List<ChatMessage>>();
    StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? subscription;
    Timer? guard;
    var stopped = false, checking = false;
    Object safeFailure(Object e) => e is FirebaseException
        ? ChatFailure(e.code == 'unavailable' ? 'networkError' : 'loadFailed')
        : e is ChatFailure
            ? e
            : const ChatFailure('invalidMessage');
    Future<void> authorize() async {
      // This rules-protected parent read checks Match, both block directions and
      // the audit gate. It must come from the server, never an offline cache.
      final snapshot =
          await parent.get(const GetOptions(source: Source.server));
      if (!snapshot.exists) throw const ChatFailure('conversationNotFound');
      final c = _conversationFrom(snapshot.data()!);
      if (c.conversationId != conversationId)
        throw const ChatFailure('invalidConversation');
      if (currentUserUid != c.userAUid && currentUserUid != c.userBUid)
        throw const ChatFailure('notParticipant');
    }

    void fail(Object e, StackTrace stack) {
      if (stopped) return;
      final failure = safeFailure(e);
      if (failure is ChatFailure && failure.code == 'networkError') {
        events.addError(failure, stack);
        return;
      }
      stopped = true;
      guard?.cancel();
      events.addError(failure, stack);
      unawaited(events.close());
    }

    try {
      await authorize();
      final query = parent
          .collection('messages')
          .orderBy('createdAt', descending: true)
          .limit(30);
      subscription = query.snapshots().listen((snapshot) async {
        try {
          // Revalidate before every delivery: an already-open listener alone
          // cannot authorize cached or late data after a block.
          await authorize();
          if (stopped) return;
          final messages = snapshot.docs
              .map((d) => ChatMessage.fromFirestore(d.data()))
              .toList();
          events.add(messages);
        } catch (e, stack) {
          fail(e, stack);
        }
      }, onError: (Object e, StackTrace stack) => fail(e, stack));
      // Also revoke an idle stream. No reverse/private block read is exposed.
      guard = Timer.periodic(const Duration(seconds: 5), (_) async {
        if (stopped || checking) return;
        checking = true;
        try {
          await authorize();
        } catch (e, stack) {
          fail(e, stack);
        } finally {
          checking = false;
        }
      });
      yield* events.stream;
    } on FirebaseException catch (e) {
      throw safeFailure(e);
    } finally {
      stopped = true;
      guard?.cancel();
      await subscription?.cancel();
      unawaited(events.close());
    }
  }

  ChatMessage _messageFor(
      String messageId, String conversationId, String senderUid, String text) {
    try {
      return ChatMessage(
          messageId: messageId,
          conversationId: conversationId,
          senderUid: senderUid,
          text: text);
    } on ArgumentError {
      throw const ChatFailure('invalidMessage');
    }
  }

  Conversation _conversationFrom(Map<String, dynamic> data) {
    try {
      final value = Conversation.fromFirestore(data);
      if (value.userAUid.compareTo(value.userBUid) >= 0 ||
          value.matchId != value.conversationId) throw const FormatException();
      return value;
    } on FormatException {
      throw const ChatFailure('invalidConversation');
    } on ArgumentError {
      throw const ChatFailure('invalidConversation');
    } on TypeError {
      throw const ChatFailure('invalidConversation');
    }
  }
}
