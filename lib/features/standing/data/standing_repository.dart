import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';

import '../../safety/domain/safety_models.dart';

enum StandingStatus { warned, suspended, closed }

/// What an administrator decided about this account, or that its owner is too
/// young. No document means that
/// nothing ever happened.
class Standing {
  const Standing(this.status, this.reason,
      {this.until, this.seen = false, this.declared = false});
  final StandingStatus status;
  final ReportReason reason;

  /// Only for a suspension; a closed account has no date.
  final DateTime? until;
  final bool seen;

  /// The member said to be under 18; nobody decided this.
  final bool declared;

  /// The server refuses everything as long as this is true.
  bool restrictsAt(DateTime now) => switch (status) {
        StandingStatus.warned => false,
        StandingStatus.suspended => until?.isAfter(now) ?? true,
        StandingStatus.closed => true,
      };

  /// Whether the member has something to read before going on.
  bool noticeAt(DateTime now) =>
      restrictsAt(now) || (status == StandingStatus.warned && !seen);

  static Standing? fromFirestore(Map<String, dynamic>? data) {
    final status = StandingStatus.values.asNameMap()[data?['status']];
    if (data == null || status == null) return null;
    final until = data['until'];
    return Standing(status,
        ReportReason.values.asNameMap()[data['reason']] ?? ReportReason.other,
        until: status == StandingStatus.suspended && until is Timestamp
            ? until.toDate()
            : null,
        seen: data['seen'] == true,
        declared: data['declared'] == true);
  }
}

abstract interface class StandingRepository {
  Stream<Standing?> watch(String uid);
  Future<void> acknowledge();
}

class FirestoreStandingRepository implements StandingRepository {
  @override
  Stream<Standing?> watch(String uid) => FirebaseFirestore.instance
      .doc('standing/$uid')
      .snapshots()
      .map((doc) => Standing.fromFirestore(doc.data()));

  @override
  Future<void> acknowledge() async {
    await FirebaseFunctions.instanceFor(region: 'europe-west1')
        .httpsCallable('acknowledgeWarning')
        .call<Object?>(<String, dynamic>{});
  }
}
