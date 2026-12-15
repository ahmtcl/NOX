import 'package:flutter_test/flutter_test.dart';
import 'package:nox/features/discovery/domain/discovery_chat_message.dart';
import 'package:nox/features/discovery/domain/discovery_conversation.dart';

void main() {
  group('DiscoveryConversation', () {
    test('uses one deterministic, namespaced ID per discovery session', () {
      expect(
        DiscoveryConversation.idFor('a_b'),
        'discovery_a_b',
      );
      expect(
        DiscoveryConversation.idFor('a_b'),
        isNot(DiscoveryConversation.idFor('a_c')),
      );
    });

    test('requires the deterministic ID and canonical participants', () {
      expect(
        () => DiscoveryConversation(
          id: 'discovery_a_b',
          sessionId: 'a_b',
          userAUid: 'b',
          userBUid: 'a',
        ),
        throwsArgumentError,
      );
      expect(
        () => DiscoveryConversation(
          id: 'other',
          sessionId: 'a_b',
          userAUid: 'a',
          userBUid: 'b',
        ),
        throwsArgumentError,
      );
    });
  });

  group('DiscoveryChatMessage', () {
    test('trims text and keeps message data scoped to its conversation', () {
      final message = DiscoveryChatMessage(
        id: 'message',
        conversationId: 'discovery_a_b',
        senderUid: 'a',
        text: ' hello ',
      );

      expect(message.text, 'hello');
      expect(message.conversationId, 'discovery_a_b');
    });

    test('rejects whitespace-only and oversized messages', () {
      expect(
        () => DiscoveryChatMessage(
          id: 'message',
          conversationId: 'discovery_a_b',
          senderUid: 'a',
          text: '   ',
        ),
        throwsArgumentError,
      );
      expect(
        () => DiscoveryChatMessage(
          id: 'message',
          conversationId: 'discovery_a_b',
          senderUid: 'a',
          text: 'x' * (DiscoveryChatMessage.maxLength + 1),
        ),
        throwsArgumentError,
      );
    });
  });
}
