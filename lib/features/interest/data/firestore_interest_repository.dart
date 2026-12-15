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
      throw InterestFailure(switch (e.code) {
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

  @override
  Future<IncomingInterestSummary> incomingSummary(String uid) async {
    try {
      final blocked =
          _safety == null ? <String>{} : await _safety.getBlockedUserIds(uid);
      final counts = await Future.wait([
        _incomingCountExcludingBlocked(uid, InteractionType.like, blocked),
        _incomingCountExcludingBlocked(
            uid, InteractionType.specialInterest, blocked)
      ]);
      return IncomingInterestSummary(
          likes: counts[0], specialInterests: counts[1]);
    } on FirebaseException catch (e) {
      throw InterestFailure(
          e.code == 'unavailable' ? 'networkError' : 'loadFailed');
    }
  }

  Future<int> _incomingCountExcludingBlocked(
      String uid, InteractionType type, Set<String> blocked) async {
    final query = _db
        .collection('interactions')
        .where('toUid', isEqualTo: uid)
        .where('type', isEqualTo: type.name);
    final total = (await query.count().get()).count ?? 0;
    if (blocked.isEmpty || total == 0) return total;
    var excluded = 0;
    final ids = blocked.toList();
    for (var index = 0; index < ids.length; index += 10) {
      final batch = ids.sublist(index, (index + 10).clamp(0, ids.length));
      excluded +=
          (await query.where('fromUid', whereIn: batch).count().get()).count ??
              0;
    }
    return (total - excluded).clamp(0, total).toInt();
  }

  @override
  Future<IncomingInteractionPage> getIncomingInteractions(String uid,
      {Object? cursor, int pageSize = 10}) async {
    try {
      Query<Map<String, dynamic>> query = _db
          .collection('interactions')
          .where('toUid', isEqualTo: uid)
          .where('type', whereIn: [
            InteractionType.like.name,
            InteractionType.specialInterest.name
          ])
          .orderBy('createdAt', descending: true)
          .limit(pageSize);
      if (cursor is DocumentSnapshot<Map<String, dynamic>>) {
        query = query.startAfterDocument(cursor);
      }
      final blocked =
          _safety == null ? <String>{} : await _safety.getBlockedUserIds(uid);
      final result = await query.get();
      final items = <Interaction>[];
      for (final doc in result.docs) {
        final data = doc.data();
        final fromUid = data['fromUid'];
        if (fromUid is! String || fromUid == uid || blocked.contains(fromUid))
          continue;
        final type = data['type'] == InteractionType.specialInterest.name
            ? InteractionType.specialInterest
            : InteractionType.like;
        final reason = SpecialInterestReason.values
            .cast<SpecialInterestReason?>()
            .firstWhere((value) => value?.name == data['specialInterestReason'],
                orElse: () => null);
        items.add(Interaction(
            fromUid: fromUid,
            toUid: uid,
            type: type,
            reason: type == InteractionType.specialInterest ? reason : null));
      }
      return IncomingInteractionPage(
          items: items,
          cursor: result.docs.length == pageSize ? result.docs.last : null);
    } on FirebaseException catch (e) {
      throw InterestFailure(
          e.code == 'unavailable' ? 'networkError' : 'loadFailed');
    }
  }
}
