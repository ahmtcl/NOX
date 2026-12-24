import '../../../core/firebase/functions_error.dart';
import 'package:cloud_functions/cloud_functions.dart';
import '../domain/discovery_session.dart';
import '../domain/discovery_session_repository.dart';

abstract interface class DiscoverySessionServerApi {
  Future<DiscoverySession> create(String a, String b, Set<String> recent);
  Future<List<DiscoverySession>> list(String uid);
}

class CallableDiscoverySessionServerApi implements DiscoverySessionServerApi {
  CallableDiscoverySessionServerApi(
      {Future<Object?> Function(String, Map<String, dynamic>)? invoke})
      : _invoke = invoke;
  final Future<Object?> Function(String, Map<String, dynamic>)? _invoke;
  Future<Map<String, dynamic>> _call(
      String name, Map<String, dynamic> data) async {
    try {
      final result = _invoke != null
          ? await _invoke(name, data)
          : (await FirebaseFunctions.instanceFor(region: 'europe-west1')
                  .httpsCallable(name)
                  .call<Object?>(data))
              .data;
      return Map<String, dynamic>.from(result as Map);
    } on FirebaseFunctionsException catch (error) {
      throw DiscoverySessionFailure(switch (error.plainCode) {
        'unauthenticated' || 'permission-denied' => 'accessDenied',
        'unavailable' || 'deadline-exceeded' => 'networkError',
        'not-found' || 'unimplemented' => 'backendUnavailable',
        _ => 'sessionOperationFailed'
      });
    } on DiscoverySessionFailure {
      rethrow;
    } catch (_) {
      throw const DiscoverySessionFailure('invalidSession');
    }
  }

  DiscoverySession _parse(Object? raw) {
    try {
      final data = Map<String, dynamic>.from(raw as Map);
      return DiscoverySession(
          id: data['id'] as String,
          userAUid: data['userAUid'] as String,
          userBUid: data['userBUid'] as String,
          status:
              DiscoverySessionStatus.values.byName(data['status'] as String),
          questionIds: List<String>.from(data['questionIds'] as List),
          currentQuestionIndex: data['currentQuestionIndex'] as int,
          userAWantsReveal: data['userAWantsReveal'] as bool,
          userBWantsReveal: data['userBWantsReveal'] as bool,
          createdAt: DateTime.fromMillisecondsSinceEpoch(
              data['createdAt'] as int,
              isUtc: true),
          updatedAt: DateTime.fromMillisecondsSinceEpoch(
              data['updatedAt'] as int,
              isUtc: true));
    } catch (_) {
      throw const DiscoverySessionFailure('invalidSession');
    }
  }

  @override
  Future<DiscoverySession> create(
      String a, String b, Set<String> recent) async {
    final id = DiscoverySession.idFor(a, b);
    final response = await _call('startDiscoverySession', {
      'userAUid': a,
      'userBUid': b,
      'recentlyUsedQuestionIds': recent.toList()
    });
    final session = _parse(response['session']);
    if (session.id != id ||
        {session.userAUid, session.userBUid}.difference({a, b}).isNotEmpty)
      throw const DiscoverySessionFailure('notParticipant');
    return session;
  }

  @override
  Future<List<DiscoverySession>> list(String uid) async {
    if (uid.isEmpty) throw const DiscoverySessionFailure('notParticipant');
    final response = await _call('listDiscoverySessions', {'limit': 50});
    if (response['sessions'] is! List)
      throw const DiscoverySessionFailure('invalidSession');
    final sessions = (response['sessions'] as List).map(_parse).toList();
    if (sessions.any((s) => s.userAUid != uid && s.userBUid != uid))
      throw const DiscoverySessionFailure('notParticipant');
    return sessions;
  }
}
