import '../../../core/firebase/functions_error.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import '../../match/domain/match.dart';
import '../../safety/domain/safety_repository.dart';
import '../domain/interaction.dart';
import '../domain/interest_repository.dart';

class FirestoreInterestRepository implements AtomicInterestRepository {
  FirestoreInterestRepository(
      {FirebaseFirestore? firestore,
      SafetyRepository? safety,
      Future<Object?> Function(Map<String, Object?>)? invoke})
      : _db = firestore ?? FirebaseFirestore.instance,
        _safety = safety,
        _invoke = invoke;
  final FirebaseFirestore _db;
  final SafetyRepository? _safety;
  final Future<Object?> Function(Map<String, Object?>)? _invoke;
  @override
  Future<void> submit(Interaction interaction) async {
    await submitWithMatch(interaction);
  }

  @override
  Future<NoxMatch?> submitWithMatch(Interaction interaction) async {
    if (!interaction.isValid) throw const InterestFailure('invalid');
    try {
      final raw = _invoke != null
          ? await _invoke(interaction.toFirestore())
          : (await FirebaseFunctions.instanceFor(region: 'europe-west1')
                  .httpsCallable('submitDiscoveryInteraction')
                  .call<Object?>(interaction.toFirestore()))
              .data;
      final response = Map<String, dynamic>.from(raw as Map);
      if (!response.containsKey('match')) throw const FormatException();
      if (response['match'] == null) return null;
      final match = Map<String, dynamic>.from(response['match'] as Map);
      final pair = [interaction.fromUid, interaction.toUid]..sort();
      if (match['id'] != NoxMatch.idFor(pair[0], pair[1]) ||
          match['userAUid'] != pair[0] ||
          match['userBUid'] != pair[1] ||
          match['status'] != 'active') throw const FormatException();
      for (final field in ['createdAt', 'updatedAt']) {
        if (match[field] != null)
          match[field] =
              Timestamp.fromMillisecondsSinceEpoch(match[field] as int);
      }
      return NoxMatch.fromFirestore(match);
    } on FirebaseFunctionsException catch (e) {
      final details = e.details;
      final reason = details is Map ? details['reason'] : null;
      if (reason == 'swipeLimit') {
        final wait = details['refreshInMs'];
        throw InterestFailure('swipeLimit',
            wait: Duration(milliseconds: wait is num ? wait.toInt() : 0));
      }
      if (reason == 'premiumRequired' || reason == 'specialLimit') {
        throw InterestFailure(reason as String);
      }
      throw InterestFailure(switch (e.plainCode) {
        'unauthenticated' || 'permission-denied' => 'accessDenied',
        'unavailable' || 'deadline-exceeded' => 'networkError',
        _ => 'saveFailed',
      });
    } catch (_) {
      throw const InterestFailure('saveFailed');
    }
  }

  @override
  Future<Set<String>> getOutgoingIds(String uid) async => (await _db
          .collection('interactions')
          .where('fromUid', isEqualTo: uid)
          .get())
      .docs
      .map((d) => d.data()['toUid'] as String)
      .toSet();
  @override
  Future<int> incomingCount(String uid, InteractionType type) async =>
      (await _db
              .collection('interactions')
              .where('toUid', isEqualTo: uid)
              .where('type', isEqualTo: type.name)
              .count()
              .get())
          .count ??
      0;

  Query<Map<String, dynamic>> _incoming(String uid) => _db
          .collection('interactions')
          .where('toUid', isEqualTo: uid)
          .where('type', whereIn: [
        InteractionType.like.name,
        InteractionType.specialInterest.name
      ]).orderBy('createdAt', descending: true);

  /// Senders among [docs] who still wait: not blocked and not answered.
  Future<Set<String>> _waiting(String uid,
      List<QueryDocumentSnapshot<Map<String, dynamic>>> docs) async {
    final blocked =
        _safety == null ? <String>{} : await _safety.getBlockedUserIds(uid);
    final ids = [
      for (final doc in docs)
        if (doc.data()['fromUid'] case final String id
            when id != uid && !blocked.contains(id))
          id
    ];
    final answered = await Future.wait([
      for (var i = 0; i < ids.length; i += 30)
        _db
            .collection('interactions')
            .where('fromUid', isEqualTo: uid)
            .where('toUid', whereIn: ids.skip(i).take(30).toList())
            .get()
    ]);
    return ids.toSet().difference({
      for (final page in answered)
        for (final doc in page.docs) doc.data()['toUid']
    });
  }

  /// Exact for the newest hundred; older ones are only counted.
  static const _summaryLimit = 100;

  @override
  Future<IncomingInterestSummary> incomingSummary(String uid) async {
    try {
      final docs = (await _incoming(uid).limit(_summaryLimit).get()).docs;
      final waiting = await _waiting(uid, docs);
      Future<int> count(InteractionType type) async {
        final mine =
            docs.where((doc) => doc.data()['type'] == type.name).toList();
        final newest =
            mine.where((doc) => waiting.contains(doc.data()['fromUid'])).length;
        if (docs.length < _summaryLimit) return newest;
        final older = await incomingCount(uid, type) - mine.length;
        return newest + (older < 0 ? 0 : older);
      }

      final counts = await Future.wait([
        count(InteractionType.like),
        count(InteractionType.specialInterest)
      ]);
      return IncomingInterestSummary(
          likes: counts[0], specialInterests: counts[1]);
    } on FirebaseException catch (e) {
      throw InterestFailure(
          e.code == 'unavailable' ? 'networkError' : 'loadFailed');
    }
  }

  @override
  Future<IncomingInteractionPage> getIncomingInteractions(String uid,
      {Object? cursor, int pageSize = 10}) async {
    try {
      final items = <Interaction>[];
      Object? next = cursor;
      // Answered people can empty a page, so read on, but only a bounded amount.
      for (var page = 0; page < 5 && items.isEmpty; page++) {
        var query = _incoming(uid).limit(pageSize);
        if (next is DocumentSnapshot<Map<String, dynamic>>) {
          query = query.startAfterDocument(next);
        }
        final docs = (await query.get()).docs;
        final waiting = await _waiting(uid, docs);
        for (final doc in docs) {
          final data = doc.data();
          final fromUid = data['fromUid'];
          if (fromUid is! String || !waiting.contains(fromUid)) continue;
          final type = data['type'] == InteractionType.specialInterest.name
              ? InteractionType.specialInterest
              : InteractionType.like;
          final reason = SpecialInterestReason.values
              .cast<SpecialInterestReason?>()
              .firstWhere(
                  (value) => value?.name == data['specialInterestReason'],
                  orElse: () => null);
          items.add(Interaction(
              fromUid: fromUid,
              toUid: uid,
              type: type,
              reason: type == InteractionType.specialInterest ? reason : null));
        }
        next = docs.length == pageSize ? docs.last : null;
        if (next == null) break;
      }
      return IncomingInteractionPage(items: items, cursor: next);
    } on FirebaseException catch (e) {
      throw InterestFailure(
          e.code == 'unavailable' ? 'networkError' : 'loadFailed');
    }
  }
}
