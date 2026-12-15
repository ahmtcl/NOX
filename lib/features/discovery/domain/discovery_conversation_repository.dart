import 'discovery_chat_message.dart';
import 'discovery_conversation.dart';
import 'discovery_session.dart';

abstract interface class DiscoveryConversationRepository {
  Future<DiscoveryConversation> createConversationIfNeeded({
    required DiscoverySession session,
    required String userUid,
  });

  Future<DiscoveryConversation?> getConversation({
    required String sessionId,
    required String userUid,
  });

  Future<DiscoveryChatMessage> sendMessage({
    required DiscoveryConversation conversation,
    required String senderUid,
    required String text,
  });

  Future<DiscoveryChatMessagePage> getMessages({
    required String conversationId,
    required String userUid,
    Object? cursor,
    int pageSize = 30,
  });

  Stream<List<DiscoveryChatMessage>> watchMessages({
    required String conversationId,
    required String userUid,
  });
}

class DiscoveryChatMessagePage {
  const DiscoveryChatMessagePage({required this.messages, this.cursor});

  final List<DiscoveryChatMessage> messages;
  final Object? cursor;
  bool get hasMore => cursor != null;
}

class DiscoveryConversationFailure implements Exception {
  const DiscoveryConversationFailure(this.code);
  final String code;
}
