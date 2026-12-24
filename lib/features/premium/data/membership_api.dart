import 'package:cloud_functions/cloud_functions.dart';

import '../domain/membership.dart';

abstract interface class MembershipApi {
  Future<Membership> load();
}

class CallableMembershipApi implements MembershipApi {
  @override
  Future<Membership> load() async {
    final result = await FirebaseFunctions.instanceFor(region: 'europe-west1')
        .httpsCallable('getMembership')
        .call<Object?>(<String, Object?>{});
    return Membership.fromServer(
        Map<String, dynamic>.from(result.data! as Map));
  }
}
