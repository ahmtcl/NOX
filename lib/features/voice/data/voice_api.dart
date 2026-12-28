import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_functions/cloud_functions.dart';

import '../../../core/firebase/functions_error.dart';
import '../../discovery/domain/discovery_chat_message.dart';
import '../../discovery/domain/discovery_conversation.dart';
import '../../discovery/domain/discovery_conversation_repository.dart';

/// Where a recording lies: the conversation and the message.
typedef VoiceRef = ({String session, String id});

/// Recordings go through the server only: it looks at who may send and hear.
abstract interface class VoiceApi {
  /// Throws a [DiscoveryConversationFailure], like a written message.
  Future<DiscoveryChatMessage> send(
      DiscoveryConversation conversation, String senderUid, Uint8List audio);
  Future<Uint8List> load(VoiceRef voice);

  /// For administrators: what [reportedUid] sent to someone who reported them.
  Future<Uint8List> loadReported(String reportedUid, VoiceRef voice);
}

class CallableVoiceApi implements VoiceApi {
  CallableVoiceApi(
      {Future<Object?> Function(String, Map<String, dynamic>)? invoke})
      : _invoke = invoke;
  final Future<Object?> Function(String, Map<String, dynamic>)? _invoke;

  Future<Map<String, dynamic>> _call(
      String name, Map<String, dynamic> data) async {
    try {
      final raw = _invoke != null
          ? await _invoke(name, data)
          : (await FirebaseFunctions.instanceFor(region: 'europe-west1')
                  .httpsCallable(name)
                  .call<Object?>(data))
              .data;
      return Map<String, dynamic>.from(raw as Map);
    } on FirebaseFunctionsException catch (error) {
      throw DiscoveryConversationFailure(switch (error.plainCode) {
        'resource-exhausted' => 'tooFast',
        'permission-denied' || 'unauthenticated' => 'notParticipant',
        // Anything else can be tried again.
        _ => 'networkError',
      });
    } catch (_) {
      throw const DiscoveryConversationFailure('networkError');
    }
  }

  @override
  Future<DiscoveryChatMessage> send(DiscoveryConversation conversation,
      String senderUid, Uint8List audio) async {
    final data = await _call('sendVoice',
        {'sessionId': conversation.sessionId, 'audio': base64Encode(audio)});
    return DiscoveryChatMessage(
        id: data['id'] as String,
        conversationId: conversation.id,
        senderUid: senderUid,
        voice: data['seconds'] as int,
        createdAt:
            DateTime.fromMillisecondsSinceEpoch((data['at'] as num).toInt()));
  }

  @override
  Future<Uint8List> load(VoiceRef voice) async => base64Decode((await _call(
      'getVoice',
      {'sessionId': voice.session, 'messageId': voice.id}))['audio'] as String);

  @override
  Future<Uint8List> loadReported(String reportedUid, VoiceRef voice) async =>
      base64Decode((await _call('getReportedVoice', {
        'uid': reportedUid,
        'session': voice.session,
        'id': voice.id
      }))['audio'] as String);
}
