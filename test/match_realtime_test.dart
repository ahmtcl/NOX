// ignore_for_file: subtype_of_sealed_class
import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:nox/features/auth/application/auth_controller.dart';
import 'package:nox/features/auth/domain/auth_user.dart';
import 'package:nox/features/match/application/match_controller.dart';
import 'package:nox/features/match/data/firestore_match_repository.dart';
import 'package:nox/features/match/domain/match.dart';
import 'package:nox/features/match/domain/match_repository.dart';
import 'package:nox/features/safety/domain/safety_repository.dart';

class DB extends Mock implements FirebaseFirestore {}

class Collection extends Mock
    implements CollectionReference<Map<String, dynamic>> {}

class QueryMock extends Mock implements Query<Map<String, dynamic>> {}

class Snapshot extends Mock implements QuerySnapshot<Map<String, dynamic>> {}

class Document extends Mock
    implements QueryDocumentSnapshot<Map<String, dynamic>> {}

class Metadata extends Mock implements SnapshotMetadata {}

class Safety extends Mock implements SafetyRepository {}

Document document(String id, String a, String b,
    {int date = 100, String status = 'active'}) {
  final d = Document();
  when(() => d.id).thenReturn(id);
  when(() => d.data()).thenReturn({
    'userAUid': a,
    'userBUid': b,
    'status': status,
    'createdAt': Timestamp.fromMillisecondsSinceEpoch(date)
  });
  return d;
}

Snapshot snapshot(List<Document> docs, {bool cache = false}) {
  final s = Snapshot(), m = Metadata();
  when(() => s.docs).thenReturn(docs);
  when(() => s.metadata).thenReturn(m);
  when(() => m.isFromCache).thenReturn(cache);
  when(() => m.hasPendingWrites).thenReturn(false);
  return s;
}

class Harness {
  final db = DB(), collection = Collection(), a = QueryMock(), b = QueryMock();
  final roles = [
    StreamController<QuerySnapshot<Map<String, dynamic>>>(),
    StreamController<QuerySnapshot<Map<String, dynamic>>>()
  ];
  String? uid = 'a';
  int cancelled = 0;
  late final FirestoreMatchRepository repo;
  Harness() {
    when(() => db.collection('matches')).thenReturn(collection);
    when(() => collection.where('userAUid', isEqualTo: 'a')).thenReturn(a);
    when(() => collection.where('userBUid', isEqualTo: 'a')).thenReturn(b);
    for (var i = 0; i < 2; i++) {
      final q = i == 0 ? a : b;
      when(() => q.where('status', isEqualTo: 'active')).thenReturn(q);
      when(() => q.snapshots(includeMetadataChanges: true))
          .thenAnswer((_) => roles[i].stream);
      roles[i].onCancel = () {
        cancelled++;
      };
    }
    repo = FirestoreMatchRepository(
        firestore: db, safety: Safety(), currentUserUid: () => uid);
  }
  Future<void> dispose() async {
    for (final s in roles) {
      await s.close();
    }
  }
}

Future<void> flush() => Future<void>.delayed(Duration.zero);

class Auth extends AuthController {
  @override
  AuthState build() => const AuthState.authenticated(
      AuthUser(id: 'a', email: null, emailVerified: true));
  void change(AuthState auth) => state = auth;
}

class Feed implements WatchMatchRepository {
  final streams = <String, List<StreamController<List<NoxMatch>>>>{};
  int active = 0;
  @override
  Stream<List<NoxMatch>> watchMatches(String uid) {
    final s = StreamController<List<NoxMatch>>(onListen: () {
      active++;
    }, onCancel: () {
      active--;
    });
    (streams[uid] ??= []).add(s);
    return s.stream;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('No one-shot query or creation');
}

void main() {
  test(
      'two scoped server snapshots validate canonical rows, deduplicate and sort stably',
      () async {
    final h = Harness();
    final lists = <List<NoxMatch>>[];
    final sub = h.repo.watchMatches('a').listen(lists.add);
    await flush();
    h.roles[0].add(snapshot([
      document('a_c', 'a', 'c', date: 200),
      document('a_b', 'a', 'b'),
      document('forged', 'a', 'z'),
      document('x_y', 'x', 'y'),
      document('a_z', 'a', 'z', status: 'closed')
    ]));
    h.roles[1].add(snapshot([document('a_b', 'a', 'b')]));
    await flush();
    expect(lists.single.map((m) => m.matchId), ['a_c', 'a_b']);
    h.roles[1].add(snapshot([document('a_b', 'a', 'b')]));
    await flush();
    expect(lists.length, 1);
    h.roles[0].add(snapshot([]));
    h.roles[1].add(snapshot([]));
    await flush();
    expect(lists.last, isEmpty);
    await sub.cancel();
    expect(h.cancelled, 2);
    await h.dispose();
  });
  test(
      'cache cannot authorize data and identical server data recovers after network error',
      () async {
    final h = Harness(), lists = <List<NoxMatch>>[], errors = <Object>[];
    final sub = h.repo.watchMatches('a').listen(lists.add, onError: errors.add);
    await flush();
    final row = document('a_b', 'a', 'b');
    h.roles[0].add(snapshot([row]));
    h.roles[1].add(snapshot([]));
    await flush();
    expect(lists.length, 1);
    h.roles[0].add(snapshot([row], cache: true));
    await flush();
    expect((errors.single as MatchFailure).code, 'networkError');
    h.roles[0].add(snapshot([row]));
    await flush();
    expect(lists.length, 2);
    await sub.cancel();
    await h.dispose();
  });
  test('permission error clears authorization and closes both subscriptions',
      () async {
    final h = Harness(), errors = <Object>[];
    final sub = h.repo.watchMatches('a').listen((_) {}, onError: errors.add);
    await flush();
    h.roles[0].addError(FirebaseException(
        plugin: 'cloud_firestore', code: 'permission-denied'));
    await flush();
    await flush();
    expect((errors.single as MatchFailure).code, 'accessCheckFailed');
    expect(h.cancelled, 2);
    await sub.cancel();
    await h.dispose();
  });
  test('late snapshot after SDK account change cannot emit old UID data',
      () async {
    final h = Harness(), lists = <List<NoxMatch>>[], errors = <Object>[];
    final sub = h.repo.watchMatches('a').listen(lists.add, onError: errors.add);
    await flush();
    h.uid = 'b';
    h.roles[0].add(snapshot([document('a_b', 'a', 'b')]));
    await flush();
    await flush();
    expect(lists, isEmpty);
    expect(errors, hasLength(1));
    expect(h.cancelled, 2);
    await sub.cancel();
    await h.dispose();
  });
  test(
      'controller receives new Match, retries, cancels on UID change/logout and disposal',
      () async {
    final repo = Feed();
    final c = ProviderContainer(overrides: [
      matchRepositoryProvider.overrideWithValue(repo),
      authControllerProvider.overrideWith(Auth.new)
    ]);
    final subscription = c.listen(matchControllerProvider, (_, __) {});
    await flush();
    expect(c.read(matchControllerProvider).isLoading, true);
    repo.streams['a']!.last.add([]);
    await flush();
    expect(c.read(matchControllerProvider).valueOrNull, isEmpty);
    repo.streams['a']!.last.add([const NoxMatch(userAUid: 'a', userBUid: 'b')]);
    await flush();
    expect(c.read(matchControllerProvider).valueOrNull, hasLength(1));
    repo.streams['a']!.last.addError(const MatchFailure('accessDenied'));
    await flush();
    expect(c.read(matchControllerProvider).hasError, true);
    final retry = c.read(matchControllerProvider.notifier).retry();
    await flush();
    repo.streams['a']!.last.add([]);
    await retry;
    expect(repo.active, 1);
    (c.read(authControllerProvider.notifier) as Auth).change(
        const AuthState.authenticated(
            AuthUser(id: 'b', email: null, emailVerified: true)));
    await flush();
    expect(repo.active, 1);
    expect(repo.streams['b'], hasLength(1));
    repo.streams['b']!.last.add([]);
    await flush();
    expect(c.read(matchControllerProvider).valueOrNull, isEmpty);
    (c.read(authControllerProvider.notifier) as Auth)
        .change(const AuthState.unauthenticated());
    await flush();
    expect(repo.active, 0);
    expect(c.read(matchControllerProvider).valueOrNull, isEmpty);
    subscription.close();
    c.dispose();
    expect(repo.active, 0);
    for (final list in repo.streams.values) {
      for (final s in list) {
        await s.close();
      }
    }
  });
}
