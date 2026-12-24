import '../../../core/firebase/functions_error.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import '../../chat/domain/conversation.dart';
import '../domain/match.dart';

class NormalBackendFailure implements Exception {
  const NormalBackendFailure(this.code);
  final String code;
}

abstract interface class NormalMatchChatApi {
  Future<NoxMatch?> createMatch(String a, String b);
  Future<Conversation> createConversation(String a, String b);
}

class CallableNormalMatchChatApi implements NormalMatchChatApi {
  CallableNormalMatchChatApi(
      {Future<Object?> Function(String, Map<String, dynamic>)? invoke})
      : _invoke = invoke;
  final Future<Object?> Function(String, Map<String, dynamic>)? _invoke;
  Future<Map<String, dynamic>> _call(String name, String a, String b) async {
    try {
      final input = {'userAUid': a, 'userBUid': b};
      final raw = _invoke != null
          ? await _invoke(name, input)
          : (await FirebaseFunctions.instanceFor(region: 'europe-west1')
                  .httpsCallable(name)
                  .call<Object?>(input))
              .data;
      return Map<String, dynamic>.from(raw as Map);
    } on FirebaseFunctionsException catch (e) {
      throw NormalBackendFailure(switch (e.plainCode) {
        'unauthenticated' || 'permission-denied' => 'accessDenied',
        'unavailable' || 'deadline-exceeded' => 'networkError',
        'not-found' || 'unimplemented' => 'backendUnavailable',
        _ => 'saveFailed'
      });
    } catch (_) {
      throw const NormalBackendFailure('invalidResponse');
    }
  }

  Map<String, dynamic> _parse(Object? raw, String a, String b) {
    try {
      final data = Map<String, dynamic>.from(raw as Map);
      final pair = [a, b]..sort();
      if (data['id'] != NoxMatch.idFor(a, b) ||
          data['userAUid'] != pair[0] ||
          data['userBUid'] != pair[1]) throw const FormatException();
      for (final field in ['createdAt', 'updatedAt']) {
        final value = data[field];
        if (value != null)
          data[field] = Timestamp.fromMillisecondsSinceEpoch(value as int);
      }
      return data;
    } catch (_) {
      throw const NormalBackendFailure('invalidResponse');
    }
  }

  @override
  Future<NoxMatch?> createMatch(String a, String b) async {
    final response = await _call('createNormalMatch', a, b);
    if (!response.containsKey('match'))
      throw const NormalBackendFailure('invalidResponse');
    if (response['match'] == null) return null;
    try {
      return NoxMatch.fromFirestore(_parse(response['match'], a, b));
    } on NormalBackendFailure {
      rethrow;
    } catch (_) {
      throw const NormalBackendFailure('invalidResponse');
    }
  }

  @override
  Future<Conversation> createConversation(String a, String b) async {
    final response = await _call('createNormalConversation', a, b);
    final data = _parse(response['conversation'], a, b);
    if (data['matchId'] != NoxMatch.idFor(a, b))
      throw const NormalBackendFailure('invalidResponse');
    try {
      return Conversation.fromFirestore(data);
    } catch (_) {
      throw const NormalBackendFailure('invalidResponse');
    }
  }
}
