import 'package:cloud_functions/cloud_functions.dart';

import '../domain/membership.dart';

abstract interface class MembershipApi {
  Future<Membership> load();

  /// Uses one boost, or fails with a [BoostFailure].
  Future<Membership> boost();
}

/// `hidden`: the member is not in discovery. `noBoost`: none left.
class BoostFailure implements Exception {
  const BoostFailure(this.code);
  final String code;
}

class CallableMembershipApi implements MembershipApi {
  Future<Membership> _call(String name) async {
    final result = await FirebaseFunctions.instanceFor(region: 'europe-west1')
        .httpsCallable(name)
        .call<Object?>(<String, Object?>{});
    return Membership.fromServer(
        Map<String, dynamic>.from(result.data! as Map));
  }

  @override
  Future<Membership> load() => _call('getMembership');

  @override
  Future<Membership> boost() async {
    try {
      return await _call('activateBoost');
    } on FirebaseFunctionsException catch (error) {
      final details = error.details;
      throw BoostFailure(
          details is Map ? '${details['reason']}' : 'unavailable');
    }
  }
}
