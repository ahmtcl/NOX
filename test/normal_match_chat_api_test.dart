import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:nox/features/chat/domain/conversation.dart';
import 'package:nox/features/chat/domain/chat_message.dart';
import 'package:nox/features/match/data/firestore_match_repository.dart';
import 'package:nox/features/match/data/normal_match_chat_api.dart';
import 'package:nox/features/match/domain/match.dart';
import 'package:nox/features/match/domain/match_repository.dart';
import 'package:nox/features/safety/domain/safety_models.dart';
import 'package:nox/features/safety/domain/safety_repository.dart';

void main() {
  test('message timestamps survive Firestore parsing', () {
    final time = Timestamp.fromMillisecondsSinceEpoch(1234);
    final value = ChatMessage.fromFirestore({
      'messageId': 'm',
      'conversationId': 'a_b',
      'senderUid': 'a',
      'text': 'hello',
      'createdAt': time,
      'updatedAt': time
    });
    expect(value.createdAt!.millisecondsSinceEpoch, 1234);
    expect(value.updatedAt!.millisecondsSinceEpoch, 1234);
  });
  const record = {
    'id': 'a_b',
    'userAUid': 'a',
    'userBUid': 'b',
    'status': 'active',
    'matchId': 'a_b',
    'createdAt': 1000,
    'updatedAt': 2000
  };
  test(
      'callable transport preserves canonical IDs and timestamps without sending actor',
      () async {
    final calls = <String>[];
    final api = CallableNormalMatchChatApi(invoke: (name, data) async {
      calls.add(name);
      expect(data, {'userAUid': 'b', 'userBUid': 'a'});
      return {name == 'createNormalMatch' ? 'match' : 'conversation': record};
    });
    final match = await api.createMatch('b', 'a');
    final conversation = await api.createConversation('b', 'a');
    expect(calls, ['createNormalMatch', 'createNormalConversation']);
    expect(match!.matchId, 'a_b');
    expect(match.createdAt!.millisecondsSinceEpoch, 1000);
    expect(conversation.conversationId, 'a_b');
    expect(conversation.updatedAt!.millisecondsSinceEpoch, 2000);
  });
  test('one-sided interest may return no Match, malformed absence cannot',
      () async {
    final api =
        CallableNormalMatchChatApi(invoke: (_, __) async => {'match': null});
    expect(await api.createMatch('a', 'b'), isNull);
    final bad = CallableNormalMatchChatApi(invoke: (_, __) async => {});
    await expectLater(
        bad.createMatch('a', 'b'), throwsA(isA<NormalBackendFailure>()));
  });
  for (final bad in [
    {...record, 'id': 'a_x'},
    {...record, 'userBUid': 'x'},
    {...record, 'status': 'closed'},
    {...record, 'createdAt': 'bad'},
  ]) {
    test('rejects malformed or foreign Match response $bad', () async {
      final api =
          CallableNormalMatchChatApi(invoke: (_, __) async => {'match': bad});
      await expectLater(
          api.createMatch('a', 'b'), throwsA(isA<NormalBackendFailure>()));
    });
  }
  test('rejects a mismatched Conversation reference', () async {
    final api = CallableNormalMatchChatApi(
        invoke: (_, __) async => {
              'conversation': {...record, 'matchId': 'a_x'}
            });
    await expectLater(
        api.createConversation('a', 'b'), throwsA(isA<NormalBackendFailure>()));
  });
  for (final code in [
    'permission-denied',
    'unauthenticated',
    'unavailable',
    'not-found'
  ]) {
    test('maps $code without interpreting denial as no Match', () async {
      final api = CallableNormalMatchChatApi(
          invoke: (_, __) async =>
              throw FirebaseFunctionsException(code: code, message: 'private'));
      await expectLater(
          api.createMatch('a', 'b'),
          throwsA(isA<NormalBackendFailure>().having(
              (e) => e.code,
              'code',
              code == 'unavailable'
                  ? 'networkError'
                  : code == 'not-found'
                      ? 'backendUnavailable'
                      : 'accessDenied')));
    });
  }
  test('Match repository only queries own block list and delegates creation',
      () async {
    final safety = _Safety(), server = _Server(), db = _Firestore();
    final repo = FirestoreMatchRepository(
        firestore: db,
        safety: safety,
        serverApi: server,
        currentUserUid: () => 'a');
    expect((await repo.createMatchIfNeeded('b', 'a'))!.matchId, 'a_b');
    expect(safety.queried, ['a']);
    expect(server.calls, 1);
    verifyNever(() => db.collection(any()));
  });
  test('own block and own permission failure stop Match creation', () async {
    final safety = _Safety(), server = _Server();
    final repo = FirestoreMatchRepository(
        firestore: _Firestore(),
        safety: safety,
        serverApi: server,
        currentUserUid: () => 'a');
    safety.blocked.add('b');
    await expectLater(repo.createMatchIfNeeded('a', 'b'),
        throwsA(isA<MatchFailure>().having((e) => e.code, 'code', 'blocked')));
    safety.blocked.clear();
    safety.fail = true;
    await expectLater(
        repo.createMatchIfNeeded('a', 'b'),
        throwsA(isA<MatchFailure>()
            .having((e) => e.code, 'code', 'accessCheckFailed')));
    expect(server.calls, 0);
  });
  test('reverse denial and local nonparticipant cannot yield a Match',
      () async {
    final server = _Server()..denied = true;
    final repo = FirestoreMatchRepository(
        firestore: _Firestore(),
        safety: _Safety(),
        serverApi: server,
        currentUserUid: () => 'a');
    await expectLater(
        repo.createMatchIfNeeded('a', 'b'),
        throwsA(
            isA<MatchFailure>().having((e) => e.code, 'code', 'accessDenied')));
    await expectLater(
        repo.createMatchIfNeeded('b', 'x'), throwsA(isA<MatchFailure>()));
    expect(server.calls, 1);
  });
}

class _Firestore extends Mock implements FirebaseFirestore {}

class _Safety implements SafetyRepository {
  final queried = <String>[], blocked = <String>{};
  bool fail = false;
  @override
  Future<Set<String>> getBlockedUserIds(String uid) async {
    queried.add(uid);
    if (fail) throw const SafetyFailure('loadFailed');
    return blocked;
  }

  @override
  Future<bool> isBlocked(String a, String b) =>
      throw StateError('Private reads forbidden');
  @override
  Future<void> blockUser(BlockedUser block) async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Server implements NormalMatchChatApi {
  int calls = 0;
  bool denied = false;
  @override
  Future<NoxMatch?> createMatch(String a, String b) async {
    calls++;
    if (denied) throw const NormalBackendFailure('accessDenied');
    return const NoxMatch(userAUid: 'a', userBUid: 'b');
  }

  @override
  Future<Conversation> createConversation(String a, String b) =>
      throw UnimplementedError();
}
