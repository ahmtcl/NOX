import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nox/features/discovery/data/discovery_session_server_api.dart';
import 'package:nox/features/discovery/domain/discovery_session.dart';
import 'package:nox/features/discovery/domain/discovery_session_repository.dart';

Map<String, dynamic> row({String other = 'b', String status = 'questions'}) => {
      'id': 'a_$other',
      'userAUid': 'a',
      'userBUid': other,
      'status': status,
      'questionIds': ['character_001', 'lifestyle_001', 'connection_001'],
      'currentQuestionIndex': status == 'questions' ? 0 : 2,
      'userAWantsReveal': false,
      'userBWantsReveal': false,
      'createdAt': 1000,
      'updatedAt': 2000,
    };
void main() {
  for (final status in DiscoverySessionStatus.values) {
    test('create preserves server ${status.name} and sends only pair/history',
        () async {
      final api = CallableDiscoverySessionServerApi(invoke: (name, data) async {
        expect(name, 'startDiscoverySession');
        expect(data, {
          'userAUid': 'b',
          'userBUid': 'a',
          'recentlyUsedQuestionIds': ['character_002']
        });
        return {'session': row(status: status.name)};
      });
      final s = await api.create('b', 'a', {'character_002'});
      expect(s.id, 'a_b');
      expect(s.status, status);
      expect(
          s.createdAt, DateTime.fromMillisecondsSinceEpoch(1000, isUtc: true));
    });
  }
  test('list is bounded and never sends a client-selected UID', () async {
    final api = CallableDiscoverySessionServerApi(invoke: (name, data) async {
      expect(name, 'listDiscoverySessions');
      expect(data, {'limit': 50});
      return {
        'sessions': [row(), row(other: 'c')],
        'nextCursor': null
      };
    });
    expect((await api.list('a')).map((s) => s.id), ['a_b', 'a_c']);
  });
  test('foreign and malformed responses fail instead of empty fallback',
      () async {
    final foreign = CallableDiscoverySessionServerApi(
        invoke: (_, __) async => {'session': row(other: 'c')});
    await expectLater(
        foreign.create('a', 'b', {}), throwsA(isA<DiscoverySessionFailure>()));
    final list = CallableDiscoverySessionServerApi(
        invoke: (_, __) async => {
              'sessions': [row()]
            });
    await expectLater(list.list('x'), throwsA(isA<DiscoverySessionFailure>()));
    final malformed = CallableDiscoverySessionServerApi(
        invoke: (_, __) async => {'sessions': null});
    await expectLater(
        malformed.list('a'),
        throwsA(isA<DiscoverySessionFailure>()
            .having((e) => e.code, 'code', 'invalidSession')));
  });
  for (final entry in {
    'permission-denied': 'accessDenied',
    'unauthenticated': 'accessDenied',
    'unavailable': 'networkError',
    'not-found': 'backendUnavailable',
    'internal': 'sessionOperationFailed'
  }.entries) {
    test('maps ${entry.key} without leaking backend details', () async {
      final api = CallableDiscoverySessionServerApi(
          invoke: (_, __) async => throw FirebaseFunctionsException(
              code: entry.key, message: 'private server details'));
      await expectLater(
          api.list('a'),
          throwsA(isA<DiscoverySessionFailure>()
              .having((e) => e.code, 'code', entry.value)));
    });
  }
}
