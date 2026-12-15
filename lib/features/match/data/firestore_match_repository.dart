import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../safety/data/firestore_safety_repository.dart';
import 'normal_match_chat_api.dart';
import '../../safety/domain/safety_repository.dart';
import '../domain/match.dart';
import '../domain/match_repository.dart';

class FirestoreMatchRepository implements WatchMatchRepository {
  FirestoreMatchRepository(
      {FirebaseFirestore? firestore,
      SafetyRepository? safety,
      NormalMatchChatApi? serverApi,
      String? Function()? currentUserUid})
      : _db = firestore ?? FirebaseFirestore.instance,
        _safety = safety ?? FirestoreSafetyRepository(),
        _server = serverApi ?? CallableNormalMatchChatApi(),
        _currentUid =
            currentUserUid ?? (() => FirebaseAuth.instance.currentUser?.uid);
  final FirebaseFirestore _db;
  final SafetyRepository _safety;
  final NormalMatchChatApi _server;
  final String? Function() _currentUid;

  @override
  Stream<List<NoxMatch>> watchMatches(String uid) {
    late StreamController<List<NoxMatch>> output;
    final subscriptions =
        <StreamSubscription<QuerySnapshot<Map<String, dynamic>>>>[];
    final snapshots = <int, QuerySnapshot<Map<String, dynamic>>>{};
    var stopped = false;
    List<NoxMatch>? last;
    Future<void> stop() async {
      if (stopped) return;
      stopped = true;
      await Future.wait(subscriptions.map((s) => s.cancel()));
      snapshots.clear();
    }

    void fail(Object error, StackTrace stack) {
      if (stopped) return;
      output.addError(
          MatchFailure(error is FirebaseException && error.code == 'unavailable'
              ? 'networkError'
              : 'accessCheckFailed'),
          stack);
      unawaited(stop().then((_) => output.close()));
    }

    void accept(int role, QuerySnapshot<Map<String, dynamic>> snapshot) {
      if (stopped) return;
      if (_currentUid() != uid) {
        fail(const MatchFailure('accessDenied'), StackTrace.current);
        return;
      }
      // Cached records cannot establish current server authorization.
      if (snapshot.metadata.isFromCache || snapshot.metadata.hasPendingWrites) {
        snapshots.remove(role);
        last = null;
        output.addError(const MatchFailure('networkError'), StackTrace.current);
        return;
      }
      snapshots[role] = snapshot;
      if (snapshots.length != 2) return;
      try {
        final matches = <String, NoxMatch>{};
        for (final document in snapshots.values.expand((s) => s.docs)) {
          final data = document.data();
          final a = data['userAUid'], b = data['userBUid'];
          if (a is! String ||
              b is! String ||
              a.isEmpty ||
              a.compareTo(b) >= 0 ||
              (uid != a && uid != b) ||
              document.id != NoxMatch.idFor(a, b) ||
              data['status'] != 'active') continue;
          matches[document.id] = NoxMatch.fromFirestore(data);
        }
        final ordered = matches.values.toList()
          ..sort((a, b) {
            final date = (b.createdAt?.millisecondsSinceEpoch ?? 0)
                .compareTo(a.createdAt?.millisecondsSinceEpoch ?? 0);
            return date == 0 ? a.matchId.compareTo(b.matchId) : date;
          });
        if (last != null &&
            last!.length == ordered.length &&
            List.generate(
                    ordered.length,
                    (i) =>
                        last![i].matchId == ordered[i].matchId &&
                        last![i].createdAt == ordered[i].createdAt &&
                        last![i].updatedAt == ordered[i].updatedAt)
                .every((same) => same)) return;
        last = ordered;
        output.add(ordered);
      } catch (error, stack) {
        fail(error, stack);
      }
    }

    output = StreamController<List<NoxMatch>>(
      onListen: () {
        try {
          if (uid.isEmpty || _currentUid() != uid) {
            fail(const MatchFailure('accessDenied'), StackTrace.current);
            return;
          }
          for (var role = 0; role < 2; role++) {
            final index = role;
            subscriptions.add(_db
                .collection('matches')
                .where(role == 0 ? 'userAUid' : 'userBUid', isEqualTo: uid)
                .where('status', isEqualTo: 'active')
                .snapshots(includeMetadataChanges: true)
                .listen((snapshot) => accept(index, snapshot), onError: fail));
          }
        } catch (error, stack) {
          fail(error, stack);
        }
      },
      onCancel: stop,
    );
    return output.stream;
  }

  @override
  Future<NoxMatch?> getMatch(String a, String b) async {
    try {
      final d = await _db.collection('matches').doc(NoxMatch.idFor(a, b)).get();
      return d.exists ? NoxMatch.fromFirestore(d.data()!) : null;
    } on FirebaseException catch (e) {
      throw MatchFailure(
          e.code == 'unavailable' ? 'networkError' : 'loadFailed');
    }
  }

  @override
  Future<NoxMatch?> createMatchIfNeeded(String a, String b) async {
    if (a.isEmpty || b.isEmpty || a == b) return null;
    final caller = _currentUid();
    if (caller == null || (caller != a && caller != b))
      throw const MatchFailure('accessDenied');
    try {
      final blocked = await _safety.getBlockedUserIds(caller);
      if (blocked.contains(caller == a ? b : a))
        throw const MatchFailure('blocked');
      return await _server.createMatch(a, b);
    } on NormalBackendFailure catch (e) {
      throw MatchFailure(e.code);
    } on SafetyFailure catch (e) {
      throw MatchFailure(
          e.code == 'networkError' ? 'networkError' : 'accessCheckFailed');
    } on FirebaseException {
      throw const MatchFailure('accessCheckFailed');
    }
  }

  @override
  Future<List<NoxMatch>> getMatches(String uid) async {
    try {
      final results = await Future.wait([
        _db.collection('matches').where('userAUid', isEqualTo: uid).get(),
        _db.collection('matches').where('userBUid', isEqualTo: uid).get()
      ]);
      return results
          .expand((q) => q.docs)
          .map((d) => NoxMatch.fromFirestore(d.data()))
          .toList();
    } on FirebaseException catch (e) {
      throw MatchFailure(
          e.code == 'unavailable' ? 'networkError' : 'loadFailed');
    }
  }
}
