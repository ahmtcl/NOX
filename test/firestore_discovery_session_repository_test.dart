// ignore_for_file: subtype_of_sealed_class

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:nox/features/discovery/data/firestore_discovery_session_repository.dart';
import 'package:nox/features/discovery/domain/discovery_session.dart';
import 'package:nox/features/discovery/domain/discovery_session_repository.dart';
import 'package:nox/features/discovery/data/discovery_session_server_api.dart';

void main() {
  late _MockFirestore firestore;
  late _MockCollection sessions;
  late _MockDocument session;
  late _MockCollection answers;
  late _MockDocument userAAnswer;
  late _MockDocument userBAnswer;
  late _MockSnapshot snapshot;
  late _MockSnapshot transactionSnapshot;
  late _MockSnapshot userAAnswerSnapshot;
  late _MockSnapshot userBAnswerSnapshot;
  late _MockTransaction transaction;
  late _RecordingServer server;
  late FirestoreDiscoverySessionRepository repository;
  var transactionExists = false;
  var writes = 0;
  var userAAnswered = false;
  var userBAnswered = false;
  Map<String, Object?>? progressionData;

  Map<String, dynamic> validData() => {
        'userAUid': 'a',
        'userBUid': 'b',
        'status': 'questions',
        'questionIds': ['character_001', 'lifestyle_001', 'connection_001'],
        'currentQuestionIndex': 0,
        'userAWantsReveal': false,
        'userBWantsReveal': false,
        'createdAt': Timestamp.now(),
        'updatedAt': Timestamp.now(),
      };

  setUp(() {
    transactionExists = false;
    writes = 0;
    userAAnswered = false;
    userBAnswered = false;
    progressionData = null;
    firestore = _MockFirestore();
    sessions = _MockCollection();
    session = _MockDocument();
    answers = _MockCollection();
    userAAnswer = _MockDocument();
    userBAnswer = _MockDocument();
    snapshot = _MockSnapshot();
    transactionSnapshot = _MockSnapshot();
    userAAnswerSnapshot = _MockSnapshot();
    userBAnswerSnapshot = _MockSnapshot();
    transaction = _MockTransaction();
    server = _RecordingServer();
    repository = FirestoreDiscoverySessionRepository(
      firestore: firestore,
      serverApi: server,
    );

    when(() => firestore.collection('discoverySessions')).thenReturn(sessions);
    when(() => sessions.doc('a_b')).thenReturn(session);
    when(() => session.collection('answers')).thenReturn(answers);
    when(() => answers.doc('character_001_a')).thenReturn(userAAnswer);
    when(() => answers.doc('character_001_b')).thenReturn(userBAnswer);
    when(() => session.get()).thenAnswer((_) async => snapshot);
    when(() => snapshot.exists).thenReturn(false);
    when(() => firestore.runTransaction<DiscoverySession>(any()))
        .thenAnswer((invocation) async {
      final handler = invocation.positionalArguments.single
          as Future<DiscoverySession> Function(Transaction);
      return handler(transaction);
    });
    when(() => transaction.get(session))
        .thenAnswer((_) async => transactionSnapshot);
    when(() => transactionSnapshot.exists).thenAnswer((_) => transactionExists);
    when(() => transactionSnapshot.data())
        .thenAnswer((_) => transactionExists ? validData() : null);
    when(() => transaction.get(userAAnswer)).thenAnswer((_) async {
      when(() => userAAnswerSnapshot.exists).thenReturn(userAAnswered);
      return userAAnswerSnapshot;
    });
    when(() => transaction.get(userBAnswer)).thenAnswer((_) async {
      when(() => userBAnswerSnapshot.exists).thenReturn(userBAnswered);
      return userBAnswerSnapshot;
    });
    when(() => transaction.set<Map<String, Object?>>(session, any()))
        .thenAnswer((invocation) {
      transactionExists = true;
      writes++;
      return transaction;
    });
    when(() => transaction.update(session, any())).thenAnswer((invocation) {
      progressionData =
          Map<String, Object?>.from(invocation.positionalArguments[1] as Map);
      return transaction;
    });
  });

  DiscoverySession sessionFor({
    int index = 0,
    DiscoverySessionStatus status = DiscoverySessionStatus.questions,
  }) {
    final data = validData();
    return DiscoverySession(
      id: 'a_b',
      userAUid: 'a',
      userBUid: 'b',
      status: status,
      questionIds: (data['questionIds'] as List).cast<String>(),
      currentQuestionIndex: index,
      userAWantsReveal: false,
      userBWantsReveal: false,
      createdAt: (data['createdAt'] as Timestamp).toDate(),
      updatedAt: (data['updatedAt'] as Timestamp).toDate(),
    );
  }

  test('getSession uses the deterministic document ID', () async {
    await repository.getSession('b', 'a');

    verify(() => sessions.doc('a_b')).called(1);
  });

  test('getSession returns null for a missing document', () async {
    expect(await repository.getSession('a', 'b'), isNull);
  });

  test('getSession parses a valid document', () async {
    when(() => snapshot.exists).thenReturn(true);
    when(() => snapshot.data()).thenReturn(validData());

    final result = await repository.getSession('a', 'b');

    expect(result?.id, 'a_b');
    expect(result?.status, DiscoverySessionStatus.questions);
  });

  test('getSession maps malformed documents to a safe failure', () async {
    when(() => snapshot.exists).thenReturn(true);
    when(() => snapshot.data()).thenReturn({'userAUid': 'a'});

    await expectLater(
      repository.getSession('a', 'b'),
      throwsA(isA<DiscoverySessionFailure>()
          .having((f) => f.code, 'code', 'invalidSession')),
    );
  });

  test(
      'server creates the expected initial session with three questions; no direct write',
      () async {
    final result = await repository.createSessionIfNeeded('b', 'a');
    expect(result.id, 'a_b');
    expect(result.userAUid, 'a');
    expect(result.userBUid, 'b');
    expect(result.status, DiscoverySessionStatus.questions);
    expect(result.questionIds, hasLength(3));
    expect(result.currentQuestionIndex, 0);
    expect(result.userAWantsReveal, isFalse);
    expect(result.userBWantsReveal, isFalse);
    expect(server.creations, 1);
    expect(writes, 0);
    verifyNever(() => session.get());
    verifyNever(() => firestore.runTransaction<DiscoverySession>(any()));
  });
  test('existing server session is reused without resetting progress',
      () async {
    server.existing =
        sessionFor(index: 2, status: DiscoverySessionStatus.hiddenChat);
    final result = await repository.createSessionIfNeeded('a', 'b');
    expect(result, same(server.existing));
    expect(result.currentQuestionIndex, 2);
    expect(server.creations, 0);
    expect(writes, 0);
  });
  test('repeated pair calls delegate deterministic identity to the server',
      () async {
    final first = await repository.createSessionIfNeeded('a', 'b');
    final second = await repository.createSessionIfNeeded('b', 'a');
    expect(first.id, 'a_b');
    expect(second, same(first));
    expect(server.creations, 1);
    expect(writes, 0);
  });
  test(
      'recent IDs reach the trusted selector rather than choosing client questions',
      () async {
    await repository.createSessionIfNeeded('a', 'b',
        recentlyUsedQuestionIds: {'character_001'});
    expect(server.recent, {'character_001'});
    expect(writes, 0);
  });
  test('server permission denial cannot fall back to Firestore creation',
      () async {
    server.error = const DiscoverySessionFailure('accessDenied');
    await expectLater(
        repository.createSessionIfNeeded('a', 'b'),
        throwsA(isA<DiscoverySessionFailure>()
            .having((e) => e.code, 'code', 'accessDenied')));
    expect(writes, 0);
    verifyNever(() => session.get());
  });

  test('rejects empty and self UIDs before Firestore access', () async {
    for (final users in [('', 'b'), ('a', 'a')]) {
      await expectLater(
        repository.getSession(users.$1, users.$2),
        throwsA(isA<DiscoverySessionFailure>()
            .having((f) => f.code, 'code', 'invalidSession')),
      );
    }
    verifyNever(() => sessions.doc(any()));
  });

  test('maps Firebase failures to a safe network failure', () async {
    when(() => session.get()).thenThrow(
      FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'),
    );

    await expectLater(
      repository.getSession('a', 'b'),
      throwsA(isA<DiscoverySessionFailure>()
          .having((f) => f.code, 'code', 'networkError')),
    );
  });

  group('session listing and watching', () {
    test('trusted list deduplicates own sessions without direct queries',
        () async {
      final first = sessionFor();
      final second = DiscoverySession(
          id: '0_a',
          userAUid: '0',
          userBUid: 'a',
          status: first.status,
          questionIds: first.questionIds,
          currentQuestionIndex: 0,
          userAWantsReveal: false,
          userBWantsReveal: false,
          createdAt: first.createdAt,
          updatedAt: first.updatedAt);
      server.items = [first, first, second];
      final values = await repository.getSessionsForUser('a');
      expect(values.map((s) => s.id).toSet(), {'a_b', '0_a'});
      expect(server.listUid, 'a');
      expect(writes, 0);
      server.error = const DiscoverySessionFailure('accessDenied');
      await expectLater(
          repository.getSessionsForUser('a'),
          throwsA(isA<DiscoverySessionFailure>()
              .having((e) => e.code, 'code', 'accessDenied')));
    });
    test('third-party server result and blank UID are rejected', () async {
      server.items = [sessionFor()];
      for (final uid in ['x', '']) {
        await expectLater(
            repository.getSessionsForUser(uid),
            throwsA(isA<DiscoverySessionFailure>()
                .having((e) => e.code, 'code', 'notParticipant')));
      }
    });
    test('session watch parses status and safely maps permission denial',
        () async {
      when(() => snapshot.exists).thenReturn(true);
      when(() => snapshot.data())
          .thenReturn({...validData(), 'status': 'closed'});
      when(() => session.snapshots()).thenAnswer((_) => Stream.value(snapshot));
      expect((await repository.watchSession('a', 'b').first)!.status,
          DiscoverySessionStatus.closed);
      when(() => session.snapshots()).thenAnswer((_) => Stream.error(
          FirebaseException(plugin: 'firestore', code: 'permission-denied')));
      await expectLater(
          repository.watchSession('a', 'b').first,
          throwsA(isA<DiscoverySessionFailure>()
              .having((e) => e.code, 'code', 'sessionLoadFailed')));
    });
  });

  group('advanceQuestion', () {
    setUp(() {
      transactionExists = true;
      userAAnswered = true;
      userBAnswered = true;
    });

    test('moves question 0 to question 1 using a server timestamp write',
        () async {
      final originalCreatedAt = DateTime.utc(2026, 9, 7);
      final storedData = validData()
        ..['createdAt'] = Timestamp.fromDate(originalCreatedAt)
        ..['updatedAt'] = Timestamp.fromDate(originalCreatedAt);
      when(() => transactionSnapshot.data()).thenReturn(storedData);
      final expectedSession = sessionFor();
      final result = await repository.advanceQuestion(
        session: expectedSession,
        userUid: 'a',
      );

      expect(result.currentQuestionIndex, 1);
      expect(result.status, DiscoverySessionStatus.questions);
      expect(progressionData?['currentQuestionIndex'], 1);
      expect(progressionData?['status'], 'questions');
      expect(progressionData?['updatedAt'], isA<FieldValue>());
      expect(result.questionIds, expectedSession.questionIds);
      expect(result.userAUid, 'a');
      expect(result.userBUid, 'b');
      expect(result.userAWantsReveal, isFalse);
      expect(result.userBWantsReveal, isFalse);
      expect(result.createdAt.toUtc(), originalCreatedAt);
    });

    test('moves question 1 to question 2', () async {
      final data = validData()..['currentQuestionIndex'] = 1;
      when(() => transactionSnapshot.data()).thenReturn(data);
      when(() => answers.doc('lifestyle_001_a')).thenReturn(userAAnswer);
      when(() => answers.doc('lifestyle_001_b')).thenReturn(userBAnswer);

      final result = await repository.advanceQuestion(
          session: sessionFor(index: 1), userUid: 'b');

      expect(result.currentQuestionIndex, 2);
      expect(result.status, DiscoverySessionStatus.questions);
    });

    test('moves completed question 2 to hidden chat without changing its index',
        () async {
      final data = validData()..['currentQuestionIndex'] = 2;
      when(() => transactionSnapshot.data()).thenReturn(data);
      when(() => answers.doc('connection_001_a')).thenReturn(userAAnswer);
      when(() => answers.doc('connection_001_b')).thenReturn(userBAnswer);

      final result = await repository.advanceQuestion(
          session: sessionFor(index: 2), userUid: 'a');

      expect(result.currentQuestionIndex, 2);
      expect(result.status, DiscoverySessionStatus.hiddenChat);
    });

    test('rejects each incomplete-answer case', () async {
      userAAnswered = false;
      await expectLater(
        repository.advanceQuestion(session: sessionFor(), userUid: 'a'),
        throwsA(isA<DiscoverySessionFailure>()
            .having((f) => f.code, 'code', 'answersIncomplete')),
      );
      userBAnswered = false;
      await expectLater(
        repository.advanceQuestion(session: sessionFor(), userUid: 'a'),
        throwsA(isA<DiscoverySessionFailure>()
            .having((f) => f.code, 'code', 'answersIncomplete')),
      );
      userAAnswered = true;
      await expectLater(
        repository.advanceQuestion(session: sessionFor(), userUid: 'a'),
        throwsA(isA<DiscoverySessionFailure>()
            .having((f) => f.code, 'code', 'answersIncomplete')),
      );
    });

    test('rejects third parties, stale sessions, and hidden chat', () async {
      await expectLater(
        repository.advanceQuestion(session: sessionFor(), userUid: 'other'),
        throwsA(isA<DiscoverySessionFailure>()
            .having((f) => f.code, 'code', 'notParticipant')),
      );
      final advanced = validData()..['currentQuestionIndex'] = 1;
      when(() => transactionSnapshot.data()).thenReturn(advanced);
      await expectLater(
        repository.advanceQuestion(session: sessionFor(), userUid: 'a'),
        throwsA(isA<DiscoverySessionFailure>()
            .having((f) => f.code, 'code', 'staleSession')),
      );
      final hiddenChat = validData()
        ..['status'] = 'hiddenChat'
        ..['currentQuestionIndex'] = 2;
      when(() => transactionSnapshot.data()).thenReturn(hiddenChat);
      await expectLater(
        repository.advanceQuestion(
            session:
                sessionFor(index: 2, status: DiscoverySessionStatus.hiddenChat),
            userUid: 'a'),
        throwsA(isA<DiscoverySessionFailure>()
            .having((f) => f.code, 'code', 'invalidSession')),
      );
    });

    test(
        'maps Firestore progression errors without leaking Firebase exceptions',
        () async {
      when(() => firestore.runTransaction<DiscoverySession>(any())).thenThrow(
        FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'),
      );

      await expectLater(
        repository.advanceQuestion(session: sessionFor(), userUid: 'a'),
        throwsA(isA<DiscoverySessionFailure>()
            .having((f) => f.code, 'code', 'sessionProgressFailed')),
      );
    });
  });
}

class _RecordingServer implements DiscoverySessionServerApi {
  DiscoverySession? existing;
  Set<String>? recent;
  int creations = 0;
  List<DiscoverySession> items = [];
  String? listUid;
  DiscoverySessionFailure? error;
  @override
  Future<DiscoverySession> create(String a, String b, Set<String> ids) async {
    if (error != null) throw error!;
    recent = ids;
    if (existing != null) return existing!;
    creations++;
    final users = [a, b]..sort();
    return existing = DiscoverySession(
        id: DiscoverySession.idFor(a, b),
        userAUid: users[0],
        userBUid: users[1],
        status: DiscoverySessionStatus.questions,
        questionIds: const ['character_001', 'lifestyle_001', 'connection_001'],
        currentQuestionIndex: 0,
        userAWantsReveal: false,
        userBWantsReveal: false,
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026));
  }

  @override
  Future<List<DiscoverySession>> list(String uid) async {
    if (error != null) throw error!;
    listUid = uid;
    return items;
  }
}

class _MockFirestore extends Mock implements FirebaseFirestore {}

class _MockCollection extends Mock
    implements CollectionReference<Map<String, dynamic>> {}

class _MockDocument extends Mock
    implements DocumentReference<Map<String, dynamic>> {}

class _MockSnapshot extends Mock
    implements DocumentSnapshot<Map<String, dynamic>> {}

class _MockTransaction extends Mock implements Transaction {}
