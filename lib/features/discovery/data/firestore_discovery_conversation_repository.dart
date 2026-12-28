import 'package:cloud_firestore/cloud_firestore.dart';

import '../../safety/data/firestore_safety_repository.dart';
import '../../safety/data/message_rate.dart';
import '../../safety/domain/safety_repository.dart';
import '../domain/discovery_chat_message.dart';
import '../domain/discovery_conversation.dart';
import '../domain/discovery_conversation_repository.dart';
import '../domain/discovery_session.dart';

class FirestoreDiscoveryConversationRepository
    implements DiscoveryConversationRepository {
  FirestoreDiscoveryConversationRepository({
    FirebaseFirestore? firestore,
    SafetyRepository? safety,
    MessageWriter? writer,
  })  : _writer = writer,
        _firestore = firestore ?? FirebaseFirestore.instance,
        _safety = safety ?? FirestoreSafetyRepository();

  static const _conversations = 'discoveryConversations';
  static const _sessions = 'discoverySessions';

  final FirebaseFirestore _firestore;
  final SafetyRepository _safety;
  final MessageWriter? _writer;

  @override
  Future<DiscoveryConversation> createConversationIfNeeded({
    required DiscoverySession session,
    required String userUid,
  }) async {
    _validateParticipant(session.userAUid, session.userBUid, userUid);
    final actual = await _sessionFor(session.id);
    _validateParticipant(actual.userAUid, actual.userBUid, userUid);
    _requireChatReady(actual.status);
    await _ensureNotBlocked(actual.userAUid, actual.userBUid, userUid);

    final reference = _conversationReference(actual.id);
    try {
      return await _firestore.runTransaction((transaction) async {
        final currentSession =
            await transaction.get(_sessionReference(actual.id));
        final checkedSession = _sessionFrom(currentSession.data(), actual.id);
        _requireChatReady(checkedSession.status);
        final existing = await transaction.get(reference);
        if (existing.exists)
          return _conversationFrom(existing.data(), reference.id);
        final conversation = DiscoveryConversation(
          id: reference.id,
          sessionId: checkedSession.id,
          userAUid: checkedSession.userAUid,
          userBUid: checkedSession.userBUid,
        );
        transaction.set(reference, {
          'sessionId': conversation.sessionId,
          'userAUid': conversation.userAUid,
          'userBUid': conversation.userBUid,
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
        return conversation;
      });
    } on DiscoveryConversationFailure {
      rethrow;
    } on FirebaseException catch (error) {
      throw DiscoveryConversationFailure(
        error.code == 'unavailable'
            ? 'networkError'
            : 'conversationCreateFailed',
      );
    }
  }

  @override
  Future<DiscoveryConversation?> getConversation({
    required String sessionId,
    required String userUid,
  }) async {
    if (sessionId.trim().isEmpty || userUid.trim().isEmpty) {
      throw const DiscoveryConversationFailure('invalidConversation');
    }
    try {
      final document = await _conversationReference(sessionId).get();
      if (!document.exists) return null;
      final conversation = _conversationFrom(document.data(), document.id);
      final session = await _sessionFor(conversation.sessionId);
      _validateConversationSession(conversation, session, userUid);
      return conversation;
    } on DiscoveryConversationFailure {
      rethrow;
    } on FirebaseException catch (error) {
      throw DiscoveryConversationFailure(
        error.code == 'unavailable' ? 'networkError' : 'conversationLoadFailed',
      );
    }
  }

  @override
  Future<DiscoveryChatMessage> sendMessage({
    required DiscoveryConversation conversation,
    required String senderUid,
    required String text,
  }) async {
    _validateParticipant(
        conversation.userAUid, conversation.userBUid, senderUid);
    final messageReference = _conversationReference(conversation.sessionId)
        .collection('messages')
        .doc();
    final message =
        _messageFor(messageReference.id, conversation.id, senderUid, text);
    try {
      final stored = await _conversationReference(conversation.sessionId).get();
      if (!stored.exists)
        throw const DiscoveryConversationFailure('invalidConversation');
      final actualConversation = _conversationFrom(stored.data(), stored.id);
      final session = await _sessionFor(actualConversation.sessionId);
      _validateConversationSession(actualConversation, session, senderUid);
      await _ensureNotBlocked(session.userAUid, session.userBUid, senderUid);
      await (_writer ?? MessageRate(_firestore).write)(
          senderUid, messageReference, {
        'id': message.id,
        'conversationId': message.conversationId,
        'senderUid': message.senderUid,
        'text': message.text,
        'createdAt': FieldValue.serverTimestamp(),
      });
      return message;
    } on DiscoveryConversationFailure {
      rethrow;
    } on MessageTooFast {
      throw const DiscoveryConversationFailure('tooFast');
    } on FirebaseException catch (error) {
      throw DiscoveryConversationFailure(
        error.code == 'unavailable' ? 'networkError' : 'messageSendFailed',
      );
    }
  }

  @override
  Future<DiscoveryChatMessagePage> getMessages({
    required String conversationId,
    required String userUid,
    Object? cursor,
    int pageSize = 30,
  }) async {
    if (pageSize <= 0 || pageSize > 100) {
      throw const DiscoveryConversationFailure('invalidConversation');
    }
    final firestoreCursor = _cursor(cursor);
    final conversation = await _conversationForAccess(conversationId, userUid);
    try {
      Query<Map<String, dynamic>> query =
          _conversationReference(conversation.sessionId)
              .collection('messages')
              .orderBy('createdAt', descending: true)
              .limit(pageSize);
      if (firestoreCursor != null)
        query = query.startAfterDocument(firestoreCursor);
      final result = await query.get();
      return DiscoveryChatMessagePage(
        messages: result.docs
            .map((document) => _messageFrom(document.data()))
            .toList(),
        cursor: result.docs.length == pageSize ? result.docs.last : null,
      );
    } on DiscoveryConversationFailure {
      rethrow;
    } on FirebaseException catch (error) {
      throw DiscoveryConversationFailure(
        error.code == 'unavailable' ? 'networkError' : 'messageLoadFailed',
      );
    }
  }

  @override
  Stream<List<DiscoveryChatMessage>> watchMessages({
    required String conversationId,
    required String userUid,
  }) async* {
    final conversation = await _conversationForAccess(conversationId, userUid);
    try {
      await for (final result in _conversationReference(conversation.sessionId)
          .collection('messages')
          .orderBy('createdAt', descending: true)
          .limit(30)
          .snapshots()) {
        yield result.docs
            .map((document) => _messageFrom(document.data()))
            .toList();
      }
    } on DiscoveryConversationFailure {
      rethrow;
    } on FirebaseException catch (error) {
      throw DiscoveryConversationFailure(
        error.code == 'unavailable' ? 'networkError' : 'messageLoadFailed',
      );
    }
  }

  Future<DiscoveryConversation> _conversationForAccess(
      String id, String userUid) async {
    if (id.trim().isEmpty || userUid.trim().isEmpty) {
      throw const DiscoveryConversationFailure('invalidConversation');
    }
    final document = await _firestore.collection(_conversations).doc(id).get();
    if (!document.exists)
      throw const DiscoveryConversationFailure('invalidConversation');
    final conversation = _conversationFrom(document.data(), document.id);
    final session = await _sessionFor(conversation.sessionId);
    _validateConversationSession(conversation, session, userUid);
    return conversation;
  }

  Future<_SessionAccess> _sessionFor(String id) async {
    try {
      final document = await _sessionReference(id).get();
      if (!document.exists)
        throw const DiscoveryConversationFailure('sessionNotReady');
      return _sessionFrom(document.data(), id);
    } on DiscoveryConversationFailure {
      rethrow;
    } on FirebaseException catch (error) {
      throw DiscoveryConversationFailure(
        error.code == 'unavailable' ? 'networkError' : 'conversationLoadFailed',
      );
    }
  }

  void _validateConversationSession(
      DiscoveryConversation conversation, _SessionAccess session, String uid) {
    _validateParticipant(conversation.userAUid, conversation.userBUid, uid);
    if (conversation.sessionId != session.id ||
        conversation.userAUid != session.userAUid ||
        conversation.userBUid != session.userBUid) {
      throw const DiscoveryConversationFailure('invalidConversation');
    }
    _requireChatReady(session.status);
  }

  void _validateParticipant(String userAUid, String userBUid, String uid) {
    if (uid.trim().isEmpty || (uid != userAUid && uid != userBUid)) {
      throw const DiscoveryConversationFailure('notParticipant');
    }
  }

  void _requireChatReady(DiscoverySessionStatus status) {
    if (status != DiscoverySessionStatus.hiddenChat &&
        status != DiscoverySessionStatus.revealed) {
      throw const DiscoveryConversationFailure('sessionNotReady');
    }
  }

  Future<void> _ensureNotBlocked(
      String userAUid, String userBUid, String userUid) async {
    // Query only the participant's own list; rules enforce reverse blocks.
    final other = userUid == userAUid ? userBUid : userAUid;
    try {
      if ((await _safety.getBlockedUserIds(userUid)).contains(other)) {
        throw const DiscoveryConversationFailure('blocked');
      }
    } on SafetyFailure catch (error) {
      throw DiscoveryConversationFailure(
          error.code == 'networkError' ? 'networkError' : 'accessCheckFailed');
    }
  }

  DocumentReference<Map<String, dynamic>> _sessionReference(String id) =>
      _firestore.collection(_sessions).doc(id);
  DocumentReference<Map<String, dynamic>> _conversationReference(
          String sessionId) =>
      _firestore
          .collection(_conversations)
          .doc(DiscoveryConversation.idFor(sessionId));

  DocumentSnapshot<Object?>? _cursor(Object? cursor) {
    if (cursor == null) return null;
    if (cursor is DocumentSnapshot<Object?>) return cursor;
    throw const DiscoveryConversationFailure('invalidConversation');
  }

  DiscoveryConversation _conversationFrom(
      Map<String, dynamic>? data, String id) {
    try {
      if (data == null ||
          data['sessionId'] is! String ||
          data['userAUid'] is! String ||
          data['userBUid'] is! String) {
        throw const FormatException();
      }
      return DiscoveryConversation(
          id: id,
          sessionId: data['sessionId'] as String,
          userAUid: data['userAUid'] as String,
          userBUid: data['userBUid'] as String);
    } on ArgumentError {
      throw const DiscoveryConversationFailure('invalidConversation');
    } on FormatException {
      throw const DiscoveryConversationFailure('invalidConversation');
    }
  }

  DiscoveryChatMessage _messageFrom(Map<String, dynamic> data) {
    try {
      final createdAt = data['createdAt'];
      if (createdAt != null && createdAt is! Timestamp) {
        throw const DiscoveryConversationFailure('invalidConversation');
      }
      return DiscoveryChatMessage(
          id: data['id'] as String,
          conversationId: data['conversationId'] as String,
          senderUid: data['senderUid'] as String,
          text: data['text'] as String? ?? '',
          voice: data['voice'] as int?,
          createdAt: (createdAt as Timestamp?)?.toDate());
    } on ArgumentError {
      throw const DiscoveryConversationFailure('invalidConversation');
    } on TypeError {
      throw const DiscoveryConversationFailure('invalidConversation');
    }
  }

  DiscoveryChatMessage _messageFor(
      String id, String conversationId, String senderUid, String text) {
    try {
      return DiscoveryChatMessage(
          id: id,
          conversationId: conversationId,
          senderUid: senderUid,
          text: text);
    } on ArgumentError {
      throw const DiscoveryConversationFailure('invalidConversation');
    }
  }

  _SessionAccess _sessionFrom(Map<String, dynamic>? data, String id) {
    try {
      if (data == null ||
          data['userAUid'] is! String ||
          data['userBUid'] is! String ||
          data['status'] is! String) throw const FormatException();
      return _SessionAccess(
          id: id,
          userAUid: data['userAUid'] as String,
          userBUid: data['userBUid'] as String,
          status:
              DiscoverySessionStatus.values.byName(data['status'] as String));
    } on ArgumentError {
      throw const DiscoveryConversationFailure('sessionNotReady');
    } on FormatException {
      throw const DiscoveryConversationFailure('sessionNotReady');
    }
  }
}

class _SessionAccess {
  const _SessionAccess(
      {required this.id,
      required this.userAUid,
      required this.userBUid,
      required this.status});
  final String id;
  final String userAUid;
  final String userBUid;
  final DiscoverySessionStatus status;
}
