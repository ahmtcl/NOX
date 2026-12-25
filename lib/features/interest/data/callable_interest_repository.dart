import '../../../core/firebase/functions_error.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import '../../match/domain/match.dart';
import '../domain/interaction.dart';
import '../domain/interest_repository.dart';

/// All interest data goes through the server, which knows the member's plan.
class CallableInterestRepository implements AtomicInterestRepository {
  CallableInterestRepository(
      {Future<Object?> Function(String name, Map<String, Object?> data)?
          invoke})
      : _invoke = invoke ?? _callable;
  final Future<Object?> Function(String name, Map<String, Object?> data)
      _invoke;

  static Future<Object?> _callable(
          String name, Map<String, Object?> data) async =>
      (await FirebaseFunctions.instanceFor(region: 'europe-west1')
              .httpsCallable(name)
              .call<Object?>(data))
          .data;

  @override
  Future<void> submit(Interaction interaction) async {
    await submitWithMatch(interaction);
  }

  @override
  Future<NoxMatch?> submitWithMatch(Interaction interaction) async {
    if (!interaction.isValid) throw const InterestFailure('invalid');
    try {
      final raw = await _invoke(
          'submitDiscoveryInteraction', interaction.toFirestore());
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
      return NoxMatch.fromFirestore(
          {...match, 'guessedFirst': response['guessedFirst'] == true});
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

  Future<Map<String, dynamic>> _load(
      String name, Map<String, Object?> data) async {
    try {
      return Map<String, dynamic>.from(await _invoke(name, data) as Map);
    } on FirebaseFunctionsException catch (e) {
      final details = e.details;
      if (details is Map && details['reason'] == 'premiumRequired') {
        throw const InterestFailure('premiumRequired');
      }
      throw InterestFailure(switch (e.plainCode) {
        'unavailable' || 'deadline-exceeded' => 'networkError',
        _ => 'loadFailed',
      });
    } catch (_) {
      throw const InterestFailure('loadFailed');
    }
  }

  @override
  Future<IncomingInterestSummary> incomingSummary(String uid) async {
    final data = await _load('getIncomingSummary', {});
    return IncomingInterestSummary(
        likes: (data['likes'] as num).toInt(),
        specialInterests: (data['specialInterests'] as num).toInt());
  }

  @override
  Future<IncomingInteractionPage> getIncomingInteractions(String uid,
      {Object? cursor, int pageSize = 10}) async {
    final data = await _load('getIncomingInterests',
        {'limit': pageSize, if (cursor != null) 'cursor': cursor});
    return IncomingInteractionPage(cursor: data['nextCursor'], items: [
      for (final item in (data['items'] as List).cast<Map>())
        Interaction(
            fromUid: item['fromUid'] as String,
            toUid: uid,
            type: InteractionType.values.byName(item['type'] as String),
            guessedFirst: item['guessedFirst'] == true,
            reason: SpecialInterestReason.values
                .where((value) => value.name == item['reason'])
                .firstOrNull)
    ]);
  }
}
