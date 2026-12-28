// ignore_for_file: subtype_of_sealed_class

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:nox/features/discovery/data/firestore_discovery_conversation_repository.dart';
import 'package:nox/features/discovery/domain/discovery_conversation.dart';
import 'package:nox/features/discovery/domain/discovery_conversation_repository.dart';
import 'package:nox/features/discovery/domain/discovery_session.dart';
import 'package:nox/features/safety/domain/safety_models.dart';
import 'package:nox/features/safety/domain/safety_repository.dart';

void main() {
  late _Firestore db;
  late _Collection sessions;
  late _Collection conversations;
  late _Document sessionRef;
  late _Document conversationRef;
  late _Snapshot sessionSnapshot;
  late _Snapshot conversationSnapshot;
  late _Snapshot transactionSession;
  late _Snapshot transactionConversation;
  late _Transaction transaction;
  late _Safety safety;
  late _Collection messages;
  late _Document messageRef;
  late List<Map<String, dynamic>> messageWrites;
  late FirestoreDiscoveryConversationRepository repository;
  var sessionStatus = 'hiddenChat';
  var conversationExists = false;
  var writes = 0;

  Map<String, dynamic> sessionData() => {
        'userAUid': 'a',
        'userBUid': 'b',
        'status': sessionStatus,
      };
  Map<String, dynamic> conversationData() => {
        'sessionId': 'a_b',
        'userAUid': 'a',
        'userBUid': 'b',
      };
  DiscoverySession supplied() => DiscoverySession(
        id: 'a_b',
        userAUid: 'a',
        userBUid: 'b',
        status: DiscoverySessionStatus.hiddenChat,
        questionIds: const ['q1', 'q2', 'q3'],
        currentQuestionIndex: 2,
        userAWantsReveal: false,
        userBWantsReveal: false,
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      );

  setUp(() {
    db = _Firestore();
    sessions = _Collection();
    conversations = _Collection();
    sessionRef = _Document();
    conversationRef = _Document();
    sessionSnapshot = _Snapshot();
    conversationSnapshot = _Snapshot();
    transactionSession = _Snapshot();
    transactionConversation = _Snapshot();
    transaction = _Transaction();
    safety = _Safety();
    messages = _Collection();
    messageRef = _Document();
    messageWrites = [];
    when(() => conversationRef.path)
        .thenReturn('discoveryConversations/discovery_a_b');
    when(() => conversationRef.collection('messages')).thenReturn(messages);
    when(() => messages.doc()).thenReturn(messageRef);
    when(() => messageRef.id).thenReturn('message-1');
    when(() => messageRef.path)
        .thenReturn('discoveryConversations/discovery_a_b/messages/message-1');
    when(() => messageRef.set(any())).thenAnswer((invocation) async {
      messageWrites.add(Map<String, dynamic>.from(
          invocation.positionalArguments.first as Map<String, dynamic>));
    });
    sessionStatus = 'hiddenChat';
    conversationExists = false;
    writes = 0;
    repository = FirestoreDiscoveryConversationRepository(
        firestore: db,
        safety: safety,
        writer: (_, message, data) => message.set(data));
    when(() => db.collection('discoverySessions')).thenReturn(sessions);
    when(() => db.collection('discoveryConversations'))
        .thenReturn(conversations);
    when(() => sessions.doc('a_b')).thenReturn(sessionRef);
    when(() => conversations.doc('discovery_a_b')).thenReturn(conversationRef);
    when(() => sessionRef.get()).thenAnswer((_) async => sessionSnapshot);
    when(() => conversationRef.get())
        .thenAnswer((_) async => conversationSnapshot);
    when(() => sessionSnapshot.exists).thenReturn(true);
    when(() => sessionSnapshot.data()).thenAnswer((_) => sessionData());
    when(() => conversationSnapshot.exists)
        .thenAnswer((_) => conversationExists);
    when(() => conversationSnapshot.data())
        .thenAnswer((_) => conversationExists ? conversationData() : null);
    when(() => conversationRef.id).thenReturn('discovery_a_b');
    when(() => conversationSnapshot.id).thenReturn('discovery_a_b');
    when(() => db.runTransaction<DiscoveryConversation>(any()))
        .thenAnswer((i) async {
      final handler = i.positionalArguments.single
          as Future<DiscoveryConversation> Function(Transaction);
      return handler(transaction);
    });
    when(() => transaction.get(sessionRef))
        .thenAnswer((_) async => transactionSession);
    when(() => transaction.get(conversationRef))
        .thenAnswer((_) async => transactionConversation);
    when(() => transactionSession.data()).thenAnswer((_) => sessionData());
    when(() => transactionConversation.exists)
        .thenAnswer((_) => conversationExists);
    when(() => transactionConversation.data())
        .thenAnswer((_) => conversationExists ? conversationData() : null);
    when(() => transaction.set<Map<String, dynamic>>(conversationRef, any()))
        .thenAnswer((_) {
      conversationExists = true;
      writes++;
      return transaction;
    });
  });

  test(
      'creates a deterministic hidden-chat conversation with sorted participants',
      () async {
    final value = await repository.createConversationIfNeeded(
        session: supplied(), userUid: 'a');
    expect(value.id, 'discovery_a_b');
    expect(value.userAUid, 'a');
    expect(value.userBUid, 'b');
    expect(writes, 1);
  });

  test(
      'allows revealed sessions and returns an existing conversation without overwrite',
      () async {
    sessionStatus = 'revealed';
    conversationExists = true;
    final value = await repository.createConversationIfNeeded(
        session: supplied(), userUid: 'b');
    expect(value.id, 'discovery_a_b');
    expect(writes, 0);
  });

  test('rejects questions, closed, and third-party create requests', () async {
    for (final status in ['questions', 'closed']) {
      sessionStatus = status;
      await expectLater(
          repository.createConversationIfNeeded(
              session: supplied(), userUid: 'a'),
          throwsA(isA<DiscoveryConversationFailure>()
              .having((e) => e.code, 'code', 'sessionNotReady')));
    }
    await expectLater(
        repository.createConversationIfNeeded(
            session: supplied(), userUid: 'x'),
        throwsA(isA<DiscoveryConversationFailure>()
            .having((e) => e.code, 'code', 'notParticipant')));
  });

  test('is duplicate-safe and rejects blocks in either direction', () async {
    await repository.createConversationIfNeeded(
        session: supplied(), userUid: 'a');
    await repository.createConversationIfNeeded(
        session: supplied(), userUid: 'b');
    expect(writes, 1);
    safety.blocked.add('a_b');
    await expectLater(
        repository.createConversationIfNeeded(
            session: supplied(), userUid: 'a'),
        throwsA(isA<DiscoveryConversationFailure>()
            .having((e) => e.code, 'code', 'blocked')));
    safety.blocked
      ..clear()
      ..add('b_a');
    when(() => sessionRef.get()).thenAnswer((_) async =>
        throw FirebaseException(
            plugin: 'firestore', code: 'permission-denied'));
    await expectLater(
        repository.createConversationIfNeeded(
            session: supplied(), userUid: 'a'),
        throwsA(isA<DiscoveryConversationFailure>()
            .having((e) => e.code, 'code', 'conversationLoadFailed')));
  });

  test('own-list permission failure cannot create a conversation', () async {
    safety.denied = true;
    await expectLater(
        repository.createConversationIfNeeded(
            session: supplied(), userUid: 'a'),
        throwsA(isA<DiscoveryConversationFailure>()
            .having((e) => e.code, 'code', 'accessCheckFailed')));
    expect(writes, 0);
  });

  test('pagination and realtime preserve server message timestamps', () async {
    conversationExists = true;
    final query = _Query();
    final result = _QuerySnapshot();
    final first = _QueryDocument(), second = _QueryDocument();
    final now = Timestamp.fromDate(DateTime.utc(2026));
    when(() => messages.orderBy('createdAt', descending: true))
        .thenReturn(query);
    when(() => query.limit(2)).thenReturn(query);
    when(() => query.limit(30)).thenReturn(query);
    when(() => query.startAfterDocument(second)).thenReturn(query);
    when(() => query.get()).thenAnswer((_) async => result);
    when(() => query.snapshots()).thenAnswer((_) => Stream.value(result));
    when(() => result.docs).thenReturn([first, second]);
    for (final entry in [(first, 'new'), (second, 'old')]) {
      when(() => entry.$1.data()).thenReturn({
        'id': entry.$2,
        'conversationId': 'discovery_a_b',
        'senderUid': 'a',
        'text': entry.$2,
        'createdAt': now
      });
    }
    final page = await repository.getMessages(
        conversationId: 'discovery_a_b', userUid: 'a', pageSize: 2);
    expect(page.messages.map((m) => m.text), ['new', 'old']);
    expect(page.messages.first.createdAt, now.toDate());
    expect(page.cursor, same(second));
    await repository.getMessages(
        conversationId: 'discovery_a_b',
        userUid: 'a',
        pageSize: 2,
        cursor: page.cursor);
    verify(() => query.startAfterDocument(second)).called(1);
    final live = await repository
        .watchMessages(conversationId: 'discovery_a_b', userUid: 'a')
        .first;
    expect(live.first.createdAt, now.toDate());
    when(() => first.data()).thenReturn({
      'id': 'new',
      'conversationId': 'discovery_a_b',
      'senderUid': 'a',
      'text': 'new',
      'createdAt': 'invalid'
    });
    await expectLater(
        repository.getMessages(
            conversationId: 'discovery_a_b', userUid: 'a', pageSize: 2),
        throwsA(isA<DiscoveryConversationFailure>()
            .having((e) => e.code, 'code', 'invalidConversation')));
  });

  test('gets a valid participant conversation and returns null when missing',
      () async {
    conversationExists = true;
    expect(
        (await repository.getConversation(sessionId: 'a_b', userUid: 'a'))?.id,
        'discovery_a_b');
    conversationExists = false;
    expect(await repository.getConversation(sessionId: 'a_b', userUid: 'a'),
        isNull);
  });

  test('rejects third parties and malformed conversations safely', () async {
    conversationExists = true;
    await expectLater(
        repository.getConversation(sessionId: 'a_b', userUid: 'x'),
        throwsA(isA<DiscoveryConversationFailure>()
            .having((e) => e.code, 'code', 'notParticipant')));
    when(() => conversationSnapshot.data()).thenReturn({'sessionId': 'a_b'});
    await expectLater(
        repository.getConversation(sessionId: 'a_b', userUid: 'a'),
        throwsA(isA<DiscoveryConversationFailure>()
            .having((e) => e.code, 'code', 'invalidConversation')));
  });

  test('maps unavailable and other conversation reads safely', () async {
    when(() => conversationRef.get())
        .thenThrow(FirebaseException(plugin: 'firestore', code: 'unavailable'));
    await expectLater(
        repository.getConversation(sessionId: 'a_b', userUid: 'a'),
        throwsA(isA<DiscoveryConversationFailure>()
            .having((e) => e.code, 'code', 'networkError')));
    when(() => conversationRef.get()).thenThrow(
        FirebaseException(plugin: 'firestore', code: 'permission-denied'));
    await expectLater(
        repository.getConversation(sessionId: 'a_b', userUid: 'a'),
        throwsA(isA<DiscoveryConversationFailure>()
            .having((e) => e.code, 'code', 'conversationLoadFailed')));
  });
  group('sendMessage', () {
    DiscoveryConversation conversation() => DiscoveryConversation(
        id: 'discovery_a_b', sessionId: 'a_b', userAUid: 'a', userBUid: 'b');

    Future<void> rejected(String code,
        {String sender = 'a', String text = 'hello'}) async {
      await expectLater(
          repository.sendMessage(
              conversation: conversation(), senderUid: sender, text: text),
          throwsA(isA<DiscoveryConversationFailure>()
              .having((e) => e.code, 'code', code)));
      expect(messageWrites, isEmpty);
      verifyNever(() => messageRef.set(any()));
    }

    setUp(() {
      conversationExists = true;
    });

    for (final status in ['hiddenChat', 'revealed']) {
      test(
          '$status participant sends to the exact discovery message path with correct fields',
          () async {
        sessionStatus = status;
        final sender = status == 'hiddenChat' ? 'a' : 'b';
        final value = await repository.sendMessage(
            conversation: conversation(), senderUid: sender, text: 'hello');
        expect(value.id, 'message-1');
        expect(value.conversationId, 'discovery_a_b');
        expect(value.senderUid, sender);
        expect(value.text, 'hello');
        expect(messageWrites, hasLength(1));
        expect(messageWrites.single, {
          'id': 'message-1',
          'conversationId': 'discovery_a_b',
          'senderUid': sender,
          'text': 'hello',
          'createdAt': FieldValue.serverTimestamp(),
        });
        expect(messageRef.path,
            'discoveryConversations/discovery_a_b/messages/message-1');
        verify(() => db.collection('discoveryConversations')).called(2);
        verify(() => db.collection('discoverySessions')).called(1);
        verifyNoMoreInteractions(db);
        verify(() => conversations.doc('discovery_a_b')).called(2);
        verifyNoMoreInteractions(conversations);
        verify(() => conversationRef.collection('messages')).called(1);
        verify(() => conversationRef.get()).called(1);
        verify(() => messages.doc()).called(1);
        verifyNoMoreInteractions(messages);
        verify(() => messageRef.set(any())).called(1);
      });
    }
    for (final status in ['questions', 'closed']) {
      test('rejects $status session without writing', () async {
        sessionStatus = status;
        await rejected('sessionNotReady');
      });
    }
    test('rejects third-party sender without writing', () async {
      await rejected('notParticipant', sender: 'x');
      verifyNever(() => conversationRef.get());
    });
    for (final direction in ['a_b', 'b_a']) {
      test('rejects block $direction without writing', () async {
        safety.blocked.add(direction);
        if (direction == 'b_a') {
          // Real rules deny the session read; the client never reads B's list.
          when(() => sessionRef.get()).thenAnswer((_) async =>
              throw FirebaseException(
                  plugin: 'firestore', code: 'permission-denied'));
        }
        await rejected(
            direction == 'a_b' ? 'blocked' : 'conversationLoadFailed');
      });
    }
    for (final entry in {
      'empty': '',
      'whitespace': ' \t\n ',
      '1001 characters': 'x' * 1001
    }.entries) {
      test('rejects ${entry.key} without writing', () async {
        await rejected('invalidConversation', text: entry.value);
        verifyNever(() => conversationRef.get());
      });
    }
    test('accepts exactly 1000 characters', () async {
      final text = 'x' * 1000;
      final value = await repository.sendMessage(
          conversation: conversation(), senderUid: 'a', text: text);
      expect(value.text, text);
      expect(messageWrites.single['text'], text);
    });
    test('trims leading and trailing whitespace before storing', () async {
      final value = await repository.sendMessage(
          conversation: conversation(),
          senderUid: 'a',
          text: ' \t hello world \n ');
      expect(value.text, 'hello world');
      expect(messageWrites.single['text'], 'hello world');
    });
    test('rejects missing conversation safely', () async {
      conversationExists = false;
      await rejected('invalidConversation');
    });
    test('rejects invalid linked session ID safely', () async {
      when(() => conversationSnapshot.data())
          .thenReturn({...conversationData(), 'sessionId': 'other'});
      await rejected('invalidConversation');
    });
    test('rejects missing linked session safely', () async {
      when(() => sessionSnapshot.exists).thenReturn(false);
      await rejected('sessionNotReady');
    });
    test(
        'rejects conversation participants that disagree with the linked session',
        () async {
      when(() => sessionSnapshot.data())
          .thenReturn({...sessionData(), 'userBUid': 'c'});
      await rejected('invalidConversation');
    });
    for (final entry in <String, Map<String, dynamic>?>{
      'null': null,
      'missing fields': {'sessionId': 'a_b'},
      'wrong field type': {...conversationData(), 'userAUid': 42},
      'invalid participants': {...conversationData(), 'userBUid': 'a'},
    }.entries) {
      test('maps malformed conversation ${entry.key} safely', () async {
        when(() => conversationSnapshot.data()).thenReturn(entry.value);
        await rejected('invalidConversation');
      });
    }
    for (final entry in <String, Map<String, dynamic>?>{
      'null': null,
      'missing fields': {'status': 'hiddenChat'},
      'wrong field type': {...sessionData(), 'userAUid': 42},
      'unknown status': {...sessionData(), 'status': 'unknown'},
    }.entries) {
      test('maps malformed session ${entry.key} safely', () async {
        when(() => sessionSnapshot.data()).thenReturn(entry.value);
        await rejected('sessionNotReady');
      });
    }
    for (final operation in [
      'conversation read',
      'session read',
      'message write'
    ]) {
      for (final code in ['unavailable', 'permission-denied']) {
        test('maps $operation $code safely', () async {
          final error = FirebaseException(plugin: 'firestore', code: code);
          if (operation == 'conversation read') {
            when(() => conversationRef.get())
                .thenAnswer((_) async => throw error);
          } else if (operation == 'session read') {
            when(() => sessionRef.get()).thenAnswer((_) async => throw error);
          } else {
            when(() => messageRef.set(any()))
                .thenAnswer((_) async => throw error);
          }
          await expectLater(
              repository.sendMessage(
                  conversation: conversation(), senderUid: 'a', text: 'hello'),
              throwsA(isA<DiscoveryConversationFailure>().having(
                  (e) => e.code,
                  'code',
                  code == 'unavailable'
                      ? 'networkError'
                      : operation == 'session read'
                          ? 'conversationLoadFailed'
                          : 'messageSendFailed')));
          expect(messageWrites, isEmpty);
          if (operation == 'message write') {
            verify(() => messageRef.set(any())).called(1);
          } else {
            verifyNever(() => messageRef.set(any()));
          }
        });
      }
    }
  });
}

class _Firestore extends Mock implements FirebaseFirestore {}

class _Collection extends Mock
    implements CollectionReference<Map<String, dynamic>> {}

class _Document extends Mock
    implements DocumentReference<Map<String, dynamic>> {}

class _Snapshot extends Mock
    implements DocumentSnapshot<Map<String, dynamic>> {}

class _Transaction extends Mock implements Transaction {}

class _Query extends Mock implements Query<Map<String, dynamic>> {}

class _QuerySnapshot extends Mock
    implements QuerySnapshot<Map<String, dynamic>> {}

class _QueryDocument extends Mock
    implements QueryDocumentSnapshot<Map<String, dynamic>> {}

class _Safety implements SafetyRepository {
  final blocked = <String>{};
  bool denied = false;
  @override
  Future<bool> isBlocked(String a, String b) async =>
      throw StateError('Discovery must not read private block documents');
  @override
  Future<void> blockUser(BlockedUser value) async {}
  @override
  Future<void> unblockUser(BlockedUser value) async {}
  @override
  Future<Set<String>> getBlockedUserIds(String uid) async {
    if (denied) throw const SafetyFailure('loadFailed');
    return blocked
        .where((id) => id.startsWith('${uid}_'))
        .map((id) => id.substring(uid.length + 1))
        .toSet();
  }

  @override
  Future<void> reportUser(UserReport value, {bool alsoBlock = false}) async {}
}
